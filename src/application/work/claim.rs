use anyhow::{Context, Result, bail};

use super::active::{board, in_checkout};
use super::queue::update_next;
use super::services::Services;
use crate::domain::work::claim::{Claim, STALE_AFTER_SECONDS, latest_mark};
use crate::domain::work::issue::{
    Comment, EXPEDITE_LABEL, Issue, RESPEC_LIMIT, awaiting_report, claim_order_returned,
    desk_sent_back, newest_signal_is, newest_signal_time, redo_requested, respecs_since_answer,
    valid_agent,
};
use crate::domain::work::ports::Repo;
use crate::domain::work::pull_request::{PullRequest, find_for_issue, rework_branch, work_branch};
use crate::domain::work::signal::{Outcome, Signal};
use crate::domain::work::stage::Stage;
use crate::domain::work::waits;

#[derive(Debug, PartialEq, Eq)]
pub enum ClaimOutcome {
    Claimed(Claim),
    /// Nothing to do; the text says why.
    Nothing(String),
}

/// What `select` found. `Available` exists in `Mode::Check` only: this
/// issue would be claimed, and nothing was posted, labelled or checked out.
#[derive(Debug, PartialEq, Eq)]
pub(super) enum Selected {
    Claimed(Claim),
    Nothing(String),
    /// The agent still holds a live claim on this issue.
    Held {
        why: String,
        issue: u64,
        stage: Stage,
    },
    Available {
        issue: u64,
        stage: Stage,
    },
}

/// Take the first issue `agent` may work on and record the claim as an
/// issue comment. Only tdd touches the working tree: it must be a clean
/// checkout of the repository, and the work branch is checked out.
/// Issues in `skip` are passed over, for example a review that waits on
/// running checks. With `only`, the agent takes and holds claims of that
/// stage only, so one worker per stage can run at the same time.
/// An issue with a `needs:<thing>` label is passed over unless `has`
/// names that thing, so a cloud worker leaves Mac-only work to a Mac.
pub fn claim(
    s: Services<'_>,
    agent: &str,
    only: Option<Stage>,
    skip: &[u64],
    has: &[String],
) -> Result<ClaimOutcome> {
    claim_with(s, agent, only, skip, has, false)
}

/// What a claim does with the work it finds.
#[derive(Clone, Copy, PartialEq, Eq)]
pub(super) enum Mode {
    /// Post the claim, prepare the branch, and write the signals that a
    /// passed-over issue needs.
    Claim,
    /// Write nothing: only say whether `Claim` would take an issue
    /// (`aw claim --check`). Both modes run the same selection code.
    Check,
}

/// `claim`, and with `rework_only` it takes only an issue that a later
/// stage sent back: a tdd issue with an open pull request or whose newest
/// signal is a review `failed`, and a spec issue whose newest signal is a
/// tdd `respec`; an issue with the `expedite` label is new work that
/// backpressure does not hold back, so it counts too. It needs `--stage tdd` or `--stage spec`. Backpressure
/// uses it: new work waits, returned work is still done.
pub fn claim_with(
    s: Services<'_>,
    agent: &str,
    only: Option<Stage>,
    skip: &[u64],
    has: &[String],
    rework_only: bool,
) -> Result<ClaimOutcome> {
    Ok(
        match select(s, agent, only, skip, has, rework_only, Mode::Claim)? {
            Selected::Claimed(claim) => ClaimOutcome::Claimed(claim),
            Selected::Nothing(why) | Selected::Held { why, .. } => ClaimOutcome::Nothing(why),
            Selected::Available { .. } => unreachable!("only a check finds an available issue"),
        },
    )
}

pub(super) fn select(
    s: Services<'_>,
    agent: &str,
    only: Option<Stage>,
    skip: &[u64],
    has: &[String],
    rework_only: bool,
    mode: Mode,
) -> Result<Selected> {
    select_with(
        s,
        agent,
        only,
        skip,
        has,
        rework_only,
        mode,
        &mut Vec::new(),
    )
}

/// `select`, and it also names each issue that was passed over because a
/// `Waits for:` target could not be read: the issue number and the target
/// (faberline/aw#804).
#[allow(clippy::too_many_arguments)]
pub(super) fn select_with(
    s: Services<'_>,
    agent: &str,
    only: Option<Stage>,
    skip: &[u64],
    has: &[String],
    rework_only: bool,
    mode: Mode,
    unreadable: &mut Vec<(u64, String)>,
) -> Result<Selected> {
    let dry = mode == Mode::Check;
    if rework_only && !matches!(only, Some(Stage::Spec | Stage::Tdd)) {
        bail!("--rework-only needs --stage spec or --stage tdd");
    }
    if !valid_agent(agent) {
        bail!("agent `{agent}` must use only a-z, 0-9 and -");
    }
    let now = s.clock.now();
    let board = board(s, agent)?;
    if let Some(active) = board.active(agent, only) {
        if !active.claim.is_stale(now) {
            return Ok(Selected::Held {
                why: format!(
                    "issue #{} ({}) is still claimed by `{agent}`; run `aw report` or `aw release` first, but only if this run made that claim (another run of `{agent}` may hold it: do not release it)",
                    active.claim.issue, active.claim.stage
                ),
                issue: active.claim.issue,
                stage: active.claim.stage,
            });
        }
        if !dry {
            s.tracker
                .delete_comment(active.comment_id)
                .with_context(|| {
                    format!(
                        "could not remove the stale claim on #{}",
                        active.claim.issue
                    )
                })?;
        }
    }

    let repo = &board.repo;
    let mut prs: Option<Vec<PullRequest>> = None;
    // An issue in tdd with an open pull request came back from review. It
    // goes before new work of the same priority (only `--stage tdd` claims
    // this way: without it, one agent mixes stages and the order of the
    // stages stays as it was), or it waits behind every
    // newer issue and review judges a stale head again. The pull requests
    // come from one request, which a tdd or review claim reads anyway.
    let mut issues = board.issues.clone();
    let mut returned: Vec<u64> = Vec::new();
    if only == Some(Stage::Tdd) {
        let all = s.tracker.open_prs()?;
        let numbers: Vec<u64> = issues
            .iter()
            .filter(|i| i.actionable_stage(agent) == Some(Stage::Tdd))
            .filter(|i| find_for_issue(&all, i.number).is_some())
            .map(|i| i.number)
            .collect();
        // The wait of a returned issue starts at its newest review `failed`
        // signal: the one that has waited longest goes first.
        let mut order = Vec::new();
        for n in &numbers {
            let at = newest_signal_time(&s.tracker.comments(*n)?, Stage::Review, Outcome::Failed)
                .unwrap_or_default();
            order.push((*n, at));
        }
        returned = numbers;
        claim_order_returned(&mut issues, &order);
        prs = Some(all);
    }
    let mut checkout: Option<bool> = None;
    let mut fetched = false;
    let mut needs_checkout = Vec::new();
    let mut needs_other = Vec::new();
    let first_unreadable = unreadable.len();

    for issue in &issues {
        if skip.contains(&issue.number) {
            continue;
        }
        let Some(stage) = issue.actionable_stage(agent) else {
            continue;
        };
        if only.is_some_and(|o| o != stage) {
            continue;
        }
        // Read the comments of one issue only when its labels let the
        // agent take it. Most claims read one issue.
        let comments = s.tracker.comments(issue.number)?;
        if !awaiting_report(stage, agent, &comments) {
            continue;
        }
        if rework_only
            && !(sent_back(stage, &comments, returned.contains(&issue.number))
                || issue.has_label(EXPEDITE_LABEL))
        {
            continue;
        }
        // The list of recent comments can miss a claim (a comment that is
        // deleted between two pages moves the later rows). The comments of
        // the issue are the full record: a claim here that is not stale
        // belongs to a run that still works.
        let own = latest_mark(&comments, agent);
        if let Some((_, mark)) = &own
            && now - mark.claimed_at < STALE_AFTER_SECONDS
        {
            return Ok(Selected::Held {
                why: format!(
                    "issue #{} ({}) is still claimed by `{agent}`; run `aw report` or `aw release` first",
                    issue.number, mark.stage
                ),
                issue: issue.number,
                stage: mark.stage,
            });
        }
        if let Some(need) = issue.missing_need(has) {
            needs_other.push(format!("#{} needs `{need}`", issue.number));
            continue;
        }
        match waits_on_open_issue(s, issue, &repo.name)? {
            Wait::None => {}
            Wait::Open => continue,
            Wait::Unreadable(target) => {
                unreadable.push((issue.number, target));
                continue;
            }
        }
        if stage == Stage::Spec && respecs_since_answer(&comments) >= RESPEC_LIMIT {
            if !dry {
                stop_respec_loop(s, issue, agent)?;
            }
            continue;
        }
        if stage == Stage::Tdd {
            if checkout.is_none() {
                checkout = Some(in_checkout(s, &repo.name)?);
            }
            if checkout == Some(false) {
                needs_checkout.push(format!("#{}", issue.number));
                continue;
            }
        }
        if stage == Stage::Spec && !dry {
            say_earlier_work(s, issue, agent, prs.as_deref());
        }
        let found = match stage {
            Stage::Spec => None,
            Stage::Tdd | Stage::Review => {
                if prs.is_none() {
                    prs = Some(s.tracker.open_prs()?);
                }
                prs.as_deref()
                    .and_then(|all| find_for_issue(all, issue.number))
                    .cloned()
            }
        };
        let pr = if stage == Stage::Review {
            match found {
                None => {
                    if !dry {
                        block(s, issue, agent, "No open pull request closes this issue.")?;
                    }
                    continue;
                }
                // One agent may review its own pull request in a later run.
                Some(pr) => Some(pr),
            }
        } else {
            // A tdd rework continues the branch of the open pull request.
            found
        };

        if dry {
            return Ok(Selected::Available {
                issue: issue.number,
                stage,
            });
        }
        let mut claim = Claim {
            repo: repo.name.clone(),
            agent: agent.to_string(),
            issue: issue.number,
            stage,
            title: issue.title.clone(),
            url: issue.url.clone(),
            branch: branch_for(stage, agent, issue, repo, pr.as_ref()),
            pr: pr.as_ref().map(|p| p.number),
            default_branch: repo.default_branch.clone(),
            claimed_at: now,
        };
        let mut superseded = None;
        if stage == Stage::Tdd {
            if !fetched {
                ready_checkout(s)?;
                fetched = true;
            }
            match prepare_work_branch(s, &mut claim, pr.as_ref(), &comments) {
                Ok(old) => superseded = old,
                Err(error) => {
                    // One issue that cannot be prepared must not stop the
                    // run (faberline/aw#542): say why on that issue, and
                    // try the next candidate. A tree that the failure left
                    // dirty stops the run, or every later issue would fail.
                    fail_prepare(s, issue, agent, &error)?;
                    if !s.workspace.is_clean()? {
                        bail!(
                            "the working tree has changes after the preparation of #{} failed: {error:#}",
                            issue.number
                        );
                    }
                    continue;
                }
            }
        }
        // A claim of a dead run that is older than the recent comments is
        // still on the issue. Remove it, so the issue shows one claim.
        if let Some((old, _)) = own {
            s.tracker.delete_comment(old).with_context(|| {
                format!("could not remove the stale claim on #{}", issue.number)
            })?;
        }
        s.tracker
            .comment(issue.number, &claim.mark().render())
            .with_context(|| format!("could not post the claim on issue #{}", issue.number))?;
        if let Some(old) = superseded {
            close_superseded(s, &old, &claim.branch)?;
        }
        return Ok(Selected::Claimed(claim));
    }

    let mut why = match only {
        Some(o) if rework_only => {
            format!("no returned {o} issue for `{agent}` is waiting on it")
        }
        Some(o) => format!("no open {o} issue for `{agent}` is waiting on it"),
        None => format!("no open issue for `{agent}` is waiting on it"),
    };
    if !needs_checkout.is_empty() {
        why.push_str(&format!(
            "; tdd on {} needs a clone of {}: run `aw claim` in it",
            needs_checkout.join(", "),
            repo.name
        ));
    }
    if !needs_other.is_empty() {
        why.push_str(&format!(
            "; passed over {}: run `aw claim --has <thing>` on a machine that has it",
            needs_other.join(", ")
        ));
    }
    if unreadable.len() > first_unreadable {
        let named: Vec<String> = unreadable[first_unreadable..]
            .iter()
            .map(|(n, target)| format!("#{n} ({target})"))
            .collect();
        why.push_str(&format!(
            "; unreadable wait: {} wait for a target that this run cannot read",
            named.join(", ")
        ));
    }
    // No review issue is left to claim. When no review pull request can
    // merge next and no update is in flight, start the CI of the next one.
    if !dry && !rework_only && matches!(only, None | Some(Stage::Review)) {
        let mut warnings = Vec::new();
        if let Some(pr) = update_next(s, &repo.default_branch, None, &mut warnings) {
            why.push_str(&format!(
                "; updated the branch of pull request #{pr}, the next in the review queue"
            ));
        }
        for warning in warnings {
            eprintln!("aw: {warning}");
        }
    }
    Ok(Selected::Nothing(why))
}

/// An issue that a later stage sent back to `stage`.
fn sent_back(stage: Stage, comments: &[Comment], open_pr: bool) -> bool {
    match stage {
        Stage::Tdd => {
            open_pr
                || newest_signal_is(comments, Stage::Review, Outcome::Failed)
                || desk_sent_back(comments)
        }
        Stage::Spec => {
            newest_signal_is(comments, Stage::Tdd, Outcome::Respec) || desk_sent_back(comments)
        }
        Stage::Review => false,
    }
}

/// What the `Waits for:` line of an issue says now.
enum Wait {
    /// No wait.
    None,
    /// A target is still open.
    Open,
    /// A target cannot be read (another repository without access, 403,
    /// 404). It counts as a wait, but it is its own reason
    /// (faberline/aw#804).
    Unreadable(String),
}

/// An issue whose `Waits for:` line names an issue that is still open is
/// passed over before any claim, so one waiting issue does not block the
/// queue. A line with no issue number gives a warning and does not wait.
fn waits_on_open_issue(s: Services<'_>, issue: &Issue, repo: &str) -> Result<Wait> {
    let body = s.tracker.issue_detail(issue.number)?.body;
    let waits = waits::parse(&body);
    for text in &waits.without_number {
        eprintln!(
            "aw: warning: #{} has a `Waits for:` line with no issue number (`{text}`); not skipped",
            issue.number
        );
    }
    let mut open = Vec::new();
    for p in &waits.prerequisites {
        // An issue never waits for itself (faberline/aw#664).
        if p.repo.is_none() && p.number == issue.number {
            continue;
        }
        let same = p.repo.as_deref().is_none_or(|r| r == repo);
        // A dependency that cannot be read (another repository without
        // access, 403, 404) is a wait for this one issue, not an error
        // for the whole stage (faberline/aw#596).
        match s
            .tracker
            .issue_is_open(if same { None } else { p.repo.as_deref() }, p.number)
        {
            Ok(true) => open.push(p.show()),
            Ok(false) => {}
            Err(err) => {
                eprintln!(
                    "aw: skipped #{}: could not read {}: {err}; treated as waiting",
                    issue.number,
                    p.show()
                );
                return Ok(Wait::Unreadable(p.show()));
            }
        }
    }
    if open.is_empty() {
        return Ok(Wait::None);
    }
    eprintln!(
        "aw: skipped #{}: waits for {}, still open",
        issue.number,
        open.join(", ")
    );
    Ok(Wait::Open)
}

fn branch_for(
    stage: Stage,
    agent: &str,
    issue: &Issue,
    repo: &Repo,
    pr: Option<&PullRequest>,
) -> String {
    match (stage, pr) {
        (Stage::Spec, _) => repo.default_branch.clone(),
        (Stage::Tdd, Some(pr)) => pr.head.clone(),
        (Stage::Tdd, None) => work_branch(agent, issue.number),
        (Stage::Review, Some(pr)) => pr.head.clone(),
        (Stage::Review, None) => unreachable!("review claims always carry a pull request"),
    }
}

/// A spec run must not say "the branch has no earlier work" without
/// looking. Say on stderr what the branch of the next tdd run and the open
/// pull requests already hold (faberline/aw#659).
fn say_earlier_work(s: Services<'_>, issue: &Issue, agent: &str, prs: Option<&[PullRequest]>) {
    let branch = work_branch(agent, issue.number);
    match s.tracker.branch_head(&branch) {
        Ok(Some(sha)) => eprintln!(
            "aw: earlier work on #{}: branch `{branch}` is on origin at {sha}. Read it \
             (`git log origin/<default>..origin/{branch}`) before the spec says the branch is new",
            issue.number
        ),
        Ok(None) => {}
        Err(err) => eprintln!(
            "aw: warning: could not read the branch `{branch}` of #{}: {err}",
            issue.number
        ),
    }
    let found = match prs {
        Some(all) => find_for_issue(all, issue.number).cloned(),
        None => match s.tracker.open_prs() {
            Ok(all) => find_for_issue(&all, issue.number).cloned(),
            Err(err) => {
                eprintln!(
                    "aw: warning: could not read the pull requests of #{}: {err}",
                    issue.number
                );
                None
            }
        },
    };
    if let Some(pr) = found {
        eprintln!(
            "aw: earlier work on #{}: pull request #{} is open on branch `{}`. Read it before you write the spec",
            issue.number, pr.number, pr.head
        );
    }
}

/// The spec and tdd stages sent this issue back and forth `RESPEC_LIMIT`
/// times with no answer of a person. Do not write a fourth spec: ask the desk
/// and hold the issue (faberline/aw#659).
fn stop_respec_loop(s: Services<'_>, issue: &Issue, agent: &str) -> Result<()> {
    eprintln!(
        "aw: skipped #{}: {RESPEC_LIMIT} tdd respec signals with no answer; asked the desk",
        issue.number
    );
    let signal = Signal {
        stage: Stage::Spec,
        agent: agent.to_string(),
        outcome: Outcome::Blocked,
    };
    let text = format!(
        "Decision: the spec and tdd runs of #{n} did not converge after {RESPEC_LIMIT} tdd respec signals\n\n\
         aw did not write a new spec. Read the respec signals above: each one names a fact that \
         the spec did not check. Decide what the next spec must cover, or change the issue. A \
         comment of a person on this issue, and removing `blocked`, starts the spec stage again.",
        n = issue.number
    );
    s.tracker
        .comment(issue.number, &signal.render(&text, None))
        .with_context(|| format!("could not comment on issue #{}", issue.number))?;
    s.tracker
        .add_labels(issue.number, &["blocked".to_string()])
        .with_context(|| format!("could not label issue #{}", issue.number))?;
    Ok(())
}

/// Record a blocked signal so the planner sees why the issue was skipped.
fn block(s: Services<'_>, issue: &Issue, agent: &str, text: &str) -> Result<()> {
    let signal = Signal {
        stage: Stage::Review,
        agent: agent.to_string(),
        outcome: Outcome::Blocked,
    };
    s.tracker
        .comment(issue.number, &signal.render(text, None))
        .with_context(|| format!("could not comment on issue #{}", issue.number))?;
    Ok(())
}

/// Record a blocked tdd signal with the error, so the planner and the
/// supervisor see why this issue was passed over. A comment of a person
/// after the signal lets the next tdd run take the issue again.
fn fail_prepare(s: Services<'_>, issue: &Issue, agent: &str, error: &anyhow::Error) -> Result<()> {
    eprintln!(
        "aw: skipped #{}: could not prepare the work branch: {error:#}",
        issue.number
    );
    let signal = Signal {
        stage: Stage::Tdd,
        agent: agent.to_string(),
        outcome: Outcome::Blocked,
    };
    let text =
        format!("aw claim could not prepare the work branch and skipped this issue:\n\n{error:#}");
    s.tracker
        .comment(issue.number, &signal.render(&text, None))
        .with_context(|| format!("could not comment on issue #{}", issue.number))?;
    Ok(())
}

/// The checkout must be clean; fetch `origin` once for the run.
fn ready_checkout(s: Services<'_>) -> Result<()> {
    if !s.workspace.is_clean()? {
        bail!("the working tree has changes; commit, stash or remove them before a tdd claim");
    }
    s.workspace.fetch().context("git fetch failed")?;
    Ok(())
}

/// Check out the tdd work branch in a clean checkout.
///
/// An open pull request branch that is behind the default branch gets
/// `git merge origin/<default>`: no rebase, no force push. A redo that the
/// spec asked for (`aw:redo`), or a merge that conflicts, starts a new
/// branch `<head>-r<k>` from the default branch instead. The pull request
/// of the old branch is returned; the caller closes it after the claim.
fn prepare_work_branch(
    s: Services<'_>,
    claim: &mut Claim,
    pr: Option<&PullRequest>,
    comments: &[crate::domain::work::issue::Comment],
) -> Result<Option<PullRequest>> {
    let ws = s.workspace;
    let upstream = format!("origin/{}", claim.default_branch);
    let pr = pr.filter(|p| p.head != claim.default_branch);
    // A clone that fetches one branch does not see the branch of the pull
    // request: the rework would start from the default branch and not push
    // (faberline/sift#258). Fetch that branch by name.
    let branch = pr.map_or(claim.branch.as_str(), |p| p.head.as_str());
    ws.fetch_branch(branch)
        .with_context(|| format!("could not fetch `{branch}` from origin"))?;
    let redo = redo_requested(comments);
    // A redo also applies when the old branch is on origin and has no open
    // pull request (faberline/aw#614). Nothing is deleted.
    if pr.is_none() && !(redo && ws.has_remote_branch(&claim.branch)?) {
        open_branch(s, claim)?;
        return Ok(None);
    }
    if !redo {
        open_branch(s, claim)?;
        if ws.contains(&upstream)?
            || ws
                .merge(&upstream)
                .with_context(|| format!("git merge {upstream} failed"))?
        {
            return Ok(None);
        }
    }
    // Redo: a fresh branch from the default branch, never a force push.
    let old = pr.map_or_else(|| claim.branch.clone(), |p| p.head.clone());
    let mut branch = rework_branch(&old);
    while ws.has_local_branch(&branch)? || ws.has_remote_branch(&branch)? {
        branch = rework_branch(&branch);
    }
    claim.branch = branch;
    claim.pr = None;
    ws.create_branch(&claim.branch, &upstream)?;
    Ok(pr.cloned())
}

fn open_branch(s: Services<'_>, claim: &Claim) -> Result<()> {
    let ws = s.workspace;
    if ws.has_local_branch(&claim.branch)? {
        align_work_branch(s, &claim.branch)?;
    } else if ws.has_remote_branch(&claim.branch)? {
        ws.create_branch(&claim.branch, &format!("origin/{}", claim.branch))?;
    } else {
        ws.create_branch(&claim.branch, &format!("origin/{}", claim.default_branch))?;
    }
    Ok(())
}

/// Point the old pull request at the new branch and close it.
fn close_superseded(s: Services<'_>, old: &PullRequest, branch: &str) -> Result<()> {
    s.tracker
        .pr_comment(
            old.number,
            &format!("Superseded: the work restarts from the default branch on `{branch}`."),
        )
        .with_context(|| format!("could not comment on #{}", old.number))?;
    s.tracker
        .close_pr(old.number)
        .with_context(|| format!("could not close #{}", old.number))?;
    Ok(())
}

/// Switch to the local work branch. The branch on `origin` is the truth
/// (faberline/aw#690): a local branch that is only behind fast-forwards; a
/// local branch with commits that `origin` lacks goes under a backup ref
/// `refs/aw/backup/<branch>-<time>`, then resets to `origin/<branch>`. The
/// checkout is clean here (`ready_checkout`); a dirty one is an error that
/// names the fix.
fn align_work_branch(s: Services<'_>, branch: &str) -> Result<()> {
    let ws = s.workspace;
    ws.switch(branch)?;
    if !ws.has_remote_branch(branch)? {
        return Ok(());
    }
    let upstream = format!("origin/{branch}");
    if ws.fast_forward(&upstream).is_ok() {
        return Ok(());
    }
    if !ws.is_clean()? {
        bail!(
            "`{branch}` has diverged from {upstream} and the working tree has changes; \
             commit, stash or remove them, then run `git branch -f {branch} {upstream}`"
        );
    }
    let backup = format!("refs/aw/backup/{branch}-{}", s.clock.now());
    ws.backup_head(&backup)
        .with_context(|| format!("could not keep `{branch}` under {backup}"))?;
    ws.reset_hard(&upstream)
        .with_context(|| format!("could not reset `{branch}` to {upstream}"))?;
    eprintln!(
        "aw: `{branch}` had commits that {upstream} lacks; kept them under {backup} and reset `{branch}` to {upstream}"
    );
    Ok(())
}

/// Switch to a local branch and bring it up to `origin` when it has one.
pub(crate) fn switch_to(s: Services<'_>, branch: &str) -> Result<()> {
    let ws = s.workspace;
    if ws.has_local_branch(branch)? {
        ws.switch(branch)?;
        if ws.has_remote_branch(branch)? {
            ws.fast_forward(&format!("origin/{branch}"))
                .with_context(|| format!("`{branch}` has diverged from origin/{branch}"))?;
        }
    } else {
        ws.create_branch(branch, &format!("origin/{branch}"))?;
    }
    Ok(())
}
