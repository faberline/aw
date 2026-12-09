//! The shape of the `aw-supervisor` skill: the rule groups that moved to
//! separate files are all there, and each rule number is defined once.

use std::collections::BTreeMap;
use std::path::PathBuf;

fn dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("plugins/faberline/skills/aw-supervisor")
}

fn read(name: &str) -> String {
    std::fs::read_to_string(dir().join(name)).unwrap_or_else(|e| panic!("{name}: {e}"))
}

fn special_files() -> Vec<String> {
    let mut names: Vec<String> = std::fs::read_dir(dir())
        .unwrap()
        .filter_map(|e| e.ok())
        .map(|e| e.file_name().to_string_lossy().to_string())
        .filter(|n| n.starts_with("special-") && n.ends_with(".md"))
        .collect();
    names.sort();
    names
}

#[test]
fn every_separate_file_is_named_in_the_main_file_and_exists() {
    let main = read("SKILL.md");
    let files = special_files();
    assert_eq!(files.len(), 5, "{files:?}");
    for name in &files {
        assert!(main.contains(&format!("`{name}`")), "{name} is not named");
    }
    // Each name in the main file is a file that exists.
    for word in main.split('`') {
        if word.starts_with("special-") && word.ends_with(".md") {
            assert!(files.iter().any(|f| f == word), "{word} does not exist");
        }
    }
}

#[test]
fn each_rule_number_is_defined_once() {
    let mut found: BTreeMap<u32, Vec<String>> = BTreeMap::new();
    let mut names = vec!["SKILL.md".to_string()];
    names.extend(special_files());
    for name in &names {
        for line in read(name).lines() {
            let Some(rest) = line.strip_prefix('#') else {
                continue;
            };
            let heading = rest.trim_start_matches('#').trim();
            let Some(tail) = heading.strip_suffix(')') else {
                continue;
            };
            let Some((_, id)) = tail.rsplit_once("(G") else {
                continue;
            };
            if let Ok(n) = id.parse::<u32>() {
                found.entry(n).or_default().push(name.clone());
            }
        }
    }
    for (n, at) in &found {
        assert_eq!(at.len(), 1, "G{n} is defined in {at:?}");
    }
    let all: Vec<u32> = found.keys().copied().collect();
    assert_eq!(all, (1..=110).collect::<Vec<u32>>());
}

/// The text of one rule of `SKILL.md`, from its heading to the next rule.
fn rule_of(main: &str, heading: &str) -> String {
    let start = main
        .find(heading)
        .unwrap_or_else(|| panic!("no rule: {heading}"));
    let rest = &main[start..];
    let end = rest[4..].find("\n### ").map_or(rest.len(), |i| i + 4);
    rest[..end].to_string()
}

#[test]
fn the_rules_of_issue_846_have_a_step_and_only_the_measurement_has_a_prompt_sentence() {
    // faberline/aw#846.
    let main = read("SKILL.md");
    let steps = &main
        [main.find("### 4. Find problems").unwrap()..main.find("### 5. Find root causes").unwrap()];
    for rule in ["(G102, below)", "(G103, below)", "(G104, below)"] {
        assert!(steps.contains(rule), "step 4 does not name {rule}");
    }
    let decisions = read("special-desk-decisions.md");
    let prompt = read("ROUTINE-PROMPT.md");

    // A number that nothing measured.
    let release = read("special-release-check.md");
    assert!(
        main.contains("`special-desk-decisions.md` (G21, G54, G102, G103, G105, G106, G108, G109)")
    );
    assert!(main.contains("`special-release-check.md` (G71, G75, G76, G78, G92, G93, G104)"));
    // Each rule that is in a separate file since this change has one pointer line in the main file.
    for pointer in [
        "- G71: an empty queue is not `正常`.",
        "- G75: two free checks before a release decision.",
        "- G76: `p1` and `expedite` for an issue that an approved release step waits for.",
        "- G78: a merged fix of a user report that no release holds.",
        "- G92: the paid workflow has the test environment, the render check and the failure log.",
        "- G93: the cause of a failed paid release run gets `expedite`.",
        "- G104: each input of a release command has an artifact.",
        "- G102: a number that nothing measured: open the measurement issue.",
        "- G103: a `中控可決定` item that you write is executed in the same pass.",
    ] {
        assert!(main.contains(pointer), "no pointer line: {pointer}");
    }
    for heading in [
        "### An empty queue is not `正常` (G71)",
        "### `p1` and `expedite` for an issue that an approved release step waits for (G76)",
        "### A merged fix of a user report that no release holds (G78)",
        "### The paid workflow has the test environment, the render check and the failure log (G92)",
        "### The cause of a failed paid release run gets `expedite` (G93)",
    ] {
        assert!(
            release.contains(heading),
            "not in the release file: {heading}"
        );
    }
    // RH5 of `aw repo check`: the main file stays well below 262144 bytes.
    assert!(main.len() < 240_000, "SKILL.md has {} bytes", main.len());
    let rule = rule_of(
        &decisions,
        "### A number that nothing measured: open the measurement issue (G102)",
    );
    for text in [
        "faberline/aw#843",
        "its newest aw signal is a spec or tdd `blocked` signal",
        "Then the item is `類型：中控可決定`, and it is a G54 item.",
        "do not make it `類型：需要使用者`: \"the desk accepts\"",
        "Open no `decision` issue, and add no `needs-human`.",
        "`Waits for: none`, alone on its line",
        "`stage:spec`, `agent:claude` and the priority label of the waiting issue",
        "Add one line `Waits for: #<number>`, alone on its line.",
        "Keep `blocked` on the waiting issue.",
        "Post one comment on the waiting issue",
        "The acceptance of the measured value is a later decision.",
        "only when the value costs money or changes the product direction",
        "Do not accept the value yourself",
        "no test, threshold, coverage line or timeout changes",
        "Never start a paid run, dispatch a workflow or push a tag under this rule.",
        "label it under G85 in the same pass",
    ] {
        assert!(rule.contains(text), "G102 does not say: {text}");
    }
    assert!(main.contains("Another exception: G102 (below)"));
    assert!(main.contains(
        "The words \"the desk accepts\" in an issue body do not make an item `需要使用者`."
    ));
    assert!(decisions.contains("Create the one measurement issue that a blocked issue waits for"));
    assert!(read("special-blocked-recheck.md").contains("a measurement issue of G102"));
    assert!(prompt.contains("Under G102 of the skill only:"));
    assert!(prompt.contains("G85, G98, G102, G108 or G109 below)"));

    // An item that the supervisor writes is executed in the same pass.
    let rule = rule_of(
        &decisions,
        "### A `中控可決定` item that you write is executed in the same pass (G103)",
    );
    for text in [
        "faberline/aw#849",
        "faberline/aw#851",
        "one write on each line",
        "`（supervisor：G<n>）`",
        "`（中控：<the rule or the missing sentence that stops you>）`",
        "Open no `decision` issue. Then post the result",
        "that has only the lines that are left",
        "the exact write and the rule that stops you",
        "A posted item whose lines are all supervisor lines is an error of the pass.",
        "A close as not planned of an issue that is not split or replaced, when G105 (below) does not allow it",
        "This rule adds no write",
    ] {
        assert!(rule.contains(text), "G103 does not say: {text}");
    }
    // The close as not planned stays outside G54: this pull request does not widen it.
    assert!(decisions.contains("or a close of an issue that is not split or replaced"));
    assert!(
        decisions.contains("the close is a desk line (G103, below), unless G105 (below) allows it")
    );
    assert!(!prompt.contains("Under G103 of the skill only:"));

    // Each input of a release command has an artifact.
    let rule = rule_of(
        &release,
        "### Each input of a release command has an artifact (G104)",
    );
    for text in [
        "faberline/aw#850",
        "`acceptance.json`",
        "List each input file",
        "actions/runs/<run id>/artifacts",
        "an `upload-artifact` step whose `path` holds the file",
        "Do not guess from the name of an artifact.",
        "`<file>：沒有 artifact`",
        "Do not write \"ready\", \"costs nothing\"",
        "a number in TWD, or `cost: not measured` (G9)",
        "Never dispatch a workflow, start a paid run or make a tag under this rule.",
        "This rule adds no write",
    ] {
        assert!(rule.contains(text), "G104 does not say: {text}");
    }
    let g75 = rule_of(
        &release,
        "### Two free checks before a release decision (G75)",
    );
    assert!(g75.contains("(G104, below)"));
    assert!(!prompt.contains("Under G104 of the skill only:"));
    assert!(prompt.contains("G103 and G104 add no write: they need no new sentence."));
}

#[test]
fn the_rule_for_a_release_tag_that_holds_a_fix_has_a_step_and_no_new_prompt_sentence() {
    // faberline/aw#841.
    let main = read("SKILL.md");
    let steps = &main
        [main.find("### 4. Find problems").unwrap()..main.find("### 5. Find root causes").unwrap()];
    assert!(steps.contains("(G101, below)"));
    assert!(main.contains("`special-blocked-recheck.md` (G10, G53, G101, G107)"));
    assert!(main.contains("G101 (a release tag that holds a fix) adds no write"));
    let file = read("special-blocked-recheck.md");
    let start = file
        .find("### A release tag that holds a fix is read, not asked (G101)")
        .expect("the G101 rule");
    let rule = &file[start..];
    for text in [
        "faberline/aw#841",
        "`merge_commit_sha` of the merged pull request that closes it",
        "compare/<merge commit>...<tag>",
        "when `behind_by` is 0 and the status is `ahead` or `identical`",
        "Read the release that `<target>` pins",
        "title starts with `release: publish` (G98)",
        "`no open release issue`",
        "the issue now waits for the open re-pin issue of `<target>`",
        "Never write \"waits for the desk\"",
        "The body edit is a G54 write",
        "send the item to the desk as a `中控可決定` item, with the exact new line",
        "Change no label under this rule.",
        "Change no test, threshold, coverage line or timeout.",
        "The routine prompt needs no new sentence.",
    ] {
        assert!(rule.contains(text), "G101 does not say: {text}");
    }
    assert!(read("special-desk-decisions.md").contains("G44, G52, G101, G102)"));
    let prompt = read("ROUTINE-PROMPT.md");
    assert!(prompt.contains("edit the `Waits for:` line in the body of a dependent issue;"));
    assert!(!prompt.contains("Under G101 of the skill only:"));
    assert!(prompt.contains("Since faberline/aw#841"));
}

#[test]
fn the_quick_exit_comes_first_and_names_the_command() {
    let main = read("SKILL.md");
    let quick = main.find("## Quick exit").expect("a Quick exit section");
    assert!(quick < main.find("## Write authorization").unwrap());
    assert!(quick < main.find("### 1. Check access").unwrap());
    assert!(main.contains("aw supervise --check --repo"));
    assert!(main.contains("<!-- aw:supervise fp="));
}

#[test]
fn the_core_pin_reason_has_a_pass_step_and_a_rule() {
    // The desk patrol of 2026-12-04: G49 was a section that no step named.
    let main = read("SKILL.md");
    let quick = &main[..main.find("## Write authorization").unwrap()];
    assert!(quick.contains("`full reason=core-pin` means"));
    assert!(quick.contains("core_pin=<pin>..<newest> core_back=<n>"));
    let steps = &main
        [main.find("### 4. Find problems").unwrap()..main.find("### 5. Find root causes").unwrap()];
    for rule in ["(G49, below)", "(G94, below)", "(G95, below)"] {
        assert!(steps.contains(rule), "step 4 does not name {rule}");
    }
    assert!(main.contains("Its title is exactly `re-pin core to <newest>`"));
    assert!(main.contains("#### A cancelled check on the newest head"));
    let prompt = read("ROUTINE-PROMPT.md");
    assert!(prompt.contains("Under G94 of the skill only:"));
    assert!(
        prompt.contains("G93, G94, G96, G98, G99, G100, G102, G105, G106, G108 or G109 above)")
    );
    assert!(prompt.contains("with the conclusion `cancelled` on its newest head"));
}

#[test]
fn the_rules_of_issue_824_have_a_step_a_field_and_a_prompt_sentence() {
    let main = read("SKILL.md");
    let quick = &main[..main.find("## Write authorization").unwrap()];
    assert!(quick.contains("`full reason=expedite-blocker` means"));
    assert!(quick.contains("expedite_blockers=<issue numbers>"));
    assert!(quick.contains("core_cr3_h=<hours>"));
    let steps = &main
        [main.find("### 4. Find problems").unwrap()..main.find("### 5. Find root causes").unwrap()];
    assert!(steps.contains("`expedite_blockers=` value that is not `none`"));
    assert!(steps.contains("(G96, below)"));
    assert!(main.contains("less than 72 hours away, or it is past"));
    // G71 is in the release rule file since faberline/aw#846.
    assert!(read("special-release-check.md").contains("the queue is also empty for this rule"));
    assert!(main.contains("### A required check that fails again after `ready` (G96)"));
    let prompt = read("ROUTINE-PROMPT.md");
    assert!(prompt.contains("add the label `expedite` to the open re-pin issue"));
    assert!(prompt.contains("or when each open issue with a stage label is `blocked`"));
    assert!(prompt.contains("Under G96 of the skill only:"));
    // The block of G96 has a wait that the check can read: G87 and G89 stay quiet.
    assert!(main.contains("(G96 blocked)"));
    assert!(prompt.contains("set the `Waits for:` line in the body of that issue"));
    // A reused issue that does not name the tag does not repeat `untagged-release`.
    assert!(main.contains("<!-- aw:untagged tag=<tag> issue=#<n> -->"));
    assert!(quick.contains("`off`"));
    assert!(quick.contains("expedite_blockers=unread"));
    // Items 5, 8 and 9 of the issue.
    assert!(quick.contains("`untagged-release`"));
    assert!(quick.contains("core_pin_ignored=<n> untagged=<tag>"));
    assert!(steps.contains("(G97, below)"));
    assert!(steps.contains("(G98, below)"));
    assert!(main.contains("### A merged release preparation with no tag (G97)"));
    assert!(main.contains("#### An issue that a spec signal asks the desk to open"));
    assert!(read("special-blocked-recheck.md").contains("`merged, not in a tag`"));
    assert!(prompt.contains("Under G98 of the skill only:"));
    let worker = std::fs::read_to_string(
        std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("plugins/faberline/skills/aw-worker/SKILL.md"),
    )
    .unwrap();
    assert!(
        worker
            .contains("Do not report `ready` while a required check of your pull request is red.")
    );
}

#[test]
fn the_rule_for_a_new_worker_issue_has_a_step_a_field_and_a_prompt_sentence() {
    // faberline/aw#831.
    let main = read("SKILL.md");
    let quick = &main[..main.find("## Write authorization").unwrap()];
    assert!(quick.contains("`full reason=unlabelled-new` means"));
    assert!(quick.contains("unlabelled_new=<issue numbers>"));
    assert!(quick.contains("unlabelled_new=unread"));
    let steps = &main
        [main.find("### 4. Find problems").unwrap()..main.find("### 5. Find root causes").unwrap()];
    assert!(steps.contains("`unlabelled_new=` value that is not `none`"));
    assert!(steps.contains("(G99, below)"));
    assert!(main.contains("### A new issue that a worker run opened with no stage label (G99)"));
    assert!(main.contains("Another exception: G99 (below)"));
    assert!(main.contains(
        "G98, G99, G100, G102, G105, G106, G108 and G109 are the only other label changes"
    ));
    assert!(main.contains("Label at most 10 issues in one pass under this rule."));
    assert!(main.contains("<!-- aw:unlabelled held=<n>,<n> -->"));
    assert!(main.contains("A younger issue that a worker run opened does not wait for this age"));
    let prompt = read("ROUTINE-PROMPT.md");
    assert!(prompt.contains("Under G99 of the skill only:"));
    assert!(prompt.contains("G96, G98, G99, G100, G102, G105, G106, G108 or G109 above)"));
}

#[test]
fn the_rule_for_a_false_worker_criterion_has_a_step_and_a_prompt_sentence() {
    // faberline/aw#834.
    let main = read("SKILL.md");
    let steps = &main
        [main.find("### 4. Find problems").unwrap()..main.find("### 5. Find root causes").unwrap()];
    assert!(steps.contains("(G100, below)"));
    let start = main
        .find("### A false criterion that a worker run wrote on a tracking or gap issue (G100)")
        .expect("the G100 rule");
    let rule = &main[start..];
    let rule = &rule[..rule[4..].find("\n### ").unwrap() + 4];
    for text in [
        "with the file and the line on the default branch",
        "removes, skips or weakens no test, threshold, coverage line or timeout",
        "no payment, no tag and no change of product direction",
        "Old criterion (kept as a record)",
        "Post one comment that starts with `desk:`",
        "Remove the label `blocked`.",
        "Set the `Waits for:` line",
        "Restate at most 3 issues in one pass.",
        "In every other case the item goes to the desk",
    ] {
        assert!(rule.contains(text), "G100 does not say: {text}");
    }
    assert!(main.contains("Another exception: G100 (below)"));
    assert!(read("special-desk-decisions.md").contains("see G100 in `SKILL.md`"));
    let prompt = read("ROUTINE-PROMPT.md");
    assert!(prompt.contains("Under G100 of the skill only:"));
    assert!(prompt.contains("G98, G99, G100, G102, G105, G106, G108 or G109 above)"));
    // faberline/aw#839: a tdd `blocked` signal, and the spec run that must block.
    assert!(steps.contains("Spec or tdd `blocked` signals"));
    for text in [
        "a spec or tdd `blocked` signal",
        "or the spec signal that it names",
        "a tdd issue keeps `stage:tdd`",
    ] {
        assert!(rule.contains(text), "G100 does not say: {text}");
    }
    assert!(
        prompt
            .contains("the newest spec or tdd `blocked` signal (or the spec signal that it names)")
    );
    assert!(prompt.contains("remove the label `blocked` and change no other label"));
    let worker = std::fs::read_to_string(
        std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("plugins/faberline/skills/aw-worker/SKILL.md"),
    )
    .unwrap();
    assert!(worker.contains("With no such record, do not write `changed: desk decision`"));
}

#[test]
fn the_core_pin_rule_opens_an_entry_issue_for_a_pin_that_is_old_on_purpose() {
    // faberline/aw#839 (comment) and faberline/aw#838.
    let main = read("SKILL.md");
    let start = main.find("(G49)\n").expect("the G49 rule");
    let rule = &main[start..];
    let rule = &rule[..rule.find("\n### ").unwrap()];
    for text in [
        "open no re-pin issue for that pin",
        "Open one issue `add intentional_old_pins entry for <dependency>`",
        "the labels `stage:spec`, `agent:claude` and `p2`",
        "Since `aw` 0.7.94 a repository with no root `Cargo.toml`",
    ] {
        assert!(rule.contains(text), "G49 does not say: {text}");
    }
    let prompt = read("ROUTINE-PROMPT.md");
    assert!(prompt.contains(
        "`p2` to the one issue that this run creates for a missing `intentional_old_pins` entry"
    ));
}

#[test]
fn g105_lets_the_supervisor_close_a_covered_issue_within_tight_limits() {
    // faberline/aw#855.
    let main = read("SKILL.md");
    let decisions = read("special-desk-decisions.md");
    let prompt = read("ROUTINE-PROMPT.md");
    let rule = rule_of(
        &decisions,
        "### Close as not planned an issue that an earlier owner answer covers (G105)",
    );
    for text in [
        "faberline/aw#851",
        "faberline/aw#855",
        "you can link it",
        "No link, no close.",
        "Do not extend an answer to a new case",
        "the label `expedite`",
        "a user report",
        "an issue for a red `main`",
        "an issue for a security advisory",
        "an open pull request that has commits",
        "Remove `blocked` and the `stage:*` label, as G83 does. Add no `stage:done`.",
        "`state_reason=not_planned`",
        "At most 3 issues in one run.",
        "No payment, no tag, no workflow start, no change of product direction.",
        "Without that sentence, G105 does not run",
    ] {
        assert!(rule.contains(text), "G105 does not say: {text}");
    }
    assert!(decisions.contains("`（supervisor：G105）`"));
    assert!(main.contains(
        "- G105: close as not planned an open issue that an earlier owner answer covers."
    ));
    assert!(
        main.contains("`special-desk-decisions.md` (G21, G54, G102, G103, G105, G106, G108, G109)")
    );
    assert!(main.contains("(G105, below)"));
    assert!(main.contains("except under G21, G54, G60, G90 and G105 (below)"));
    assert!(main.len() < 240_000, "SKILL.md has {} bytes", main.len());
    // The prompt has the sentence and the number in both exception lists.
    assert!(prompt.contains("Under G105 of the skill only:"));
    assert!(prompt.contains("G99, G100, G102, G105, G106, G108 or G109 above), merge"));
    assert!(prompt.contains("(except under G21, G54, G60, G90 or G105 above,"));
    assert!(prompt.contains(
        "(at most 3 issues in one run); under G105, make no payment, tag or workflow start"
    ));
}

#[test]
fn g106_executes_only_the_narrowing_option_of_a_g88_item() {
    // faberline/aw#857.
    let main = read("SKILL.md");
    let decisions = read("special-desk-decisions.md");
    let prompt = read("ROUTINE-PROMPT.md");
    let rule = rule_of(
        &decisions,
        "### The narrowing option of a G88 item is executed in the same pass (G106)",
    );
    for text in [
        "faberline/aw#852",
        "faberline/aw#857",
        "The four checks of G88 pass in this pass.",
        "The option only narrows text that the split wrote.",
        "The parent issue has no such sentence",
        "A spec signal of the issue and its newest `blocked` signal name the same narrowing.",
        "its head already has the narrowing",
        "or the pull request does not have it, this rule does not apply",
        "No test is removed, skipped or made weaker.",
        "No threshold, coverage line or timeout changes (G45).",
        "no change of production code, no payment, no tag and no change of product direction",
        "Old criterion (kept as a record)",
        "Post one comment that starts with `desk:`",
        "Remove the label `blocked`. Change no other label.",
        "Open no `decision` issue for the item.",
        "that close is a G54 write",
        "`（supervisor：G106）`",
        "At most 1 issue in one run.",
        "Each other option of a G88 item stays with the desk or the owner",
        "Without that sentence, G106 does not run: the item goes to the desk as G88 says.",
    ] {
        assert!(rule.contains(text), "G106 does not say: {text}");
    }
    // G88 and the list of writes say the same.
    let g88 = rule_of(&main, "### An acceptance conflict that a split wrote (G88)");
    assert!(g88.contains("Execute it under G106 (below) when each check of G106 is true"));
    assert!(g88.contains("In every other case do not edit the criterion yourself"));
    assert!(main.contains("You execute it only under G106; otherwise the desk decides (G88)."));
    assert!(main.contains("Another exception: G106 (below)"));
    assert!(main.contains("(G106, below)"));
    assert!(
        main.contains("- G106: the narrowing option of a G88 item is executed in the same pass.")
    );
    assert!(decisions.contains("You execute that option only under G106 (below)."));
    assert!(main.len() < 240_000, "SKILL.md has {} bytes", main.len());
    assert!(prompt.contains("Under G106 of the skill only:"));
    assert!(prompt.contains("(at most 1 issue in one run); the narrowing must remove, skip or weaken no test, threshold, coverage line or timeout"));
    assert!(prompt.contains("Without them, G106 does not run"));
}

#[test]
fn g107_sets_waits_for_none_only_when_every_target_is_closed_completed() {
    // faberline/aw#861.
    let main = read("SKILL.md");
    let file = read("special-blocked-recheck.md");
    let prompt = read("ROUTINE-PROMPT.md");
    let g89 = rule_of(
        &main,
        "### An issue that waits for a target that no run can read (G89)",
    );
    // Each branch of G89: an open target, every target closed completed, and the desk path.
    for text in [
        "2. When one target is open, the issue waits for a real blocker. Do nothing.",
        "3. When you read every target, and each one is `closed` with `state_reason` `completed`: set the body line to `Waits for: none` yourself under G107 (below), and open no `pipeline` issue for it.",
        "4. In every other case with no open target (you cannot read a target, a target is `closed` with `not_planned` or with another reason, or the routine prompt has no `G107` sentence), open or update one `pipeline(<repo>)` issue",
        "Outside G107, do not edit the body of the issue",
        "Do this for at most 5 issues in one run; an issue of G107 counts.",
        "The body edit and the comment of step 3 are the writes of G107.",
    ] {
        assert!(g89.contains(text), "G89 does not say: {text}");
    }
    let rule = rule_of(
        &file,
        "### Each target of an unreadable wait is closed as completed (G107)",
    );
    for text in [
        "faberline/aw#859",
        "faberline/aw#860",
        "faberline/aw#861",
        "each one is `closed` with `state_reason` `completed`",
        "an open target is a real blocker: do nothing",
        "No target is `closed` with `not_planned` or with another reason, and no read failed.",
        "use step 4 of G89: the `pipeline(<repo>)` issue for the desk",
        "Read the body and the labels of the issue again (G19).",
        "Replace that one line with `Waits for: none`, alone on its line. Change no other line.",
        "It names each target with its `closed_at`.",
        "Open no `pipeline` issue for it.",
        "at most 5 issues in one run",
        "Change no label, and do not claim the issue.",
        "Without that sentence, G107 does not run: G89 opens or updates the `pipeline(<repo>)` issue",
    ] {
        assert!(rule.contains(text), "G107 does not say: {text}");
    }
    assert!(main.contains("Another exception: G107 (below)"));
    assert!(main.contains("- G107: each target of an unreadable wait is closed as completed."));
    assert!(main.len() < 240_000, "SKILL.md has {} bytes", main.len());
    assert!(prompt.contains("Under G107 of the skill only:"));
    assert!(prompt.contains(
        "set that one body line to `Waits for: none`, change no other line and no label"
    ));
    assert!(prompt.contains("(at most 5 issues in one run, counted together with G89)"));
    assert!(prompt.contains("Without the sentence, G107 does not run"));
}

#[test]
fn g108_opens_the_issue_in_the_other_repository_only_with_source_evidence_at_a_release_tag() {
    // faberline/aw#864.
    let main = read("SKILL.md");
    let decisions = read("special-desk-decisions.md");
    let prompt = read("ROUTINE-PROMPT.md");
    let rule = rule_of(
        &decisions,
        "### A cause in another repository that a `blocked` signal proves with the code at a release tag (G108)",
    );
    for text in [
        "faberline/aw#862",
        "faberline/aw#864",
        // Branch: all four conditions are true.
        "is a spec or tdd signal with the outcome `blocked`",
        "It names another repository as the place of the fix",
        "You read the named code yourself at the newest release tag of that repository",
        "the file path and the line numbers, and the code still has the defect",
        "Search the closed issues too, and name each closed issue that asked for the same thing.",
        "The new issue changes no data, no acceptance criterion of an existing issue, no cost, no label of another issue and no product direction.",
        "It weakens no test and no threshold.",
        "`stage:spec`, `agent:claude` and the priority label of the waiting issue (`p2` when it has none)",
        "Add `expedite` only when the waiting issue has `expedite`.",
        "`Waits for: none`, alone on its line",
        "one line `Waits for: <owner>/<repo>#<number>`, alone on its line",
        "Post one comment on the waiting issue",
        // Branch: the code at the newest tag has no defect.
        "When the code at that tag does not have the defect, this rule does not apply.",
        // Branch: a change of acceptance or cost, or another false condition.
        "When one of them is false, do not use this rule: the item goes to the desk as before",
        // Branch: an open issue already covers it.
        "when an open issue of step 3 covers the defect, open no new issue, and do steps 7 to 9 with its number",
        "At most 1 new issue in one run.",
        "Post no comment there.",
        "Never start a paid run, dispatch a workflow, change a pin or push a tag under this rule.",
        "Without that sentence, G108 does not run: send the item to the desk as a `中控可決定` item",
    ] {
        assert!(rule.contains(text), "G108 does not say: {text}");
    }
    let g79 = rule_of(
        &main,
        "### A cause in another repository that a spec signal proves (G79)",
    );
    assert!(g79.contains("Test G108 (below) first"));
    assert!(g79.contains("and G79, G108 and G109 do not open the issue"));
    assert!(main.contains("Another exception: G108 (below)"));
    assert!(main.contains("(G108, below)"));
    assert!(main.contains("- G108: a cause in another repository that a `blocked` signal proves with the code at a release tag."));
    assert!(
        decisions.contains("each write in another repository, except under G79, G108 and G109.")
    );
    assert!(main.len() < 240_000, "SKILL.md has {} bytes", main.len());
    // The prompt has the sentence, the create list, the label list and the core line.
    assert!(prompt.contains("Under G108 of the skill only:"));
    assert!(prompt.contains("G78, G79, G85, G98, G102, G108 or G109 below)"));
    assert!(prompt.contains(
        "- faberline/core: read only. No writes, except the one G79, G108 or G109 issue above."
    ));
    assert!(prompt.contains(
        "(at most 1 new issue in one run); under G108, make no other write in the other repository"
    ));
    assert!(prompt.contains("Without them, G108 does not run"));
    // G107 changes no label and closes nothing: it is in no exception list.
    assert!(!prompt.contains("G107 above)"));
    assert!(!prompt.contains("G107 or"));
}

#[test]
fn g109_opens_an_investigation_issue_for_logs_of_another_repository_with_no_proved_cause() {
    // faberline/aw#875.
    let main = read("SKILL.md");
    let decisions = read("special-desk-decisions.md");
    let prompt = read("ROUTINE-PROMPT.md");
    let rule = rule_of(
        &decisions,
        "### A failure with logs from another repository and no proved cause (G109)",
    );
    for text in [
        "faberline/aw#874",
        "faberline/aw#875",
        "Test G79 and G108 first.",
        "you open ONE investigation issue in the other repository yourself",
        // Branch: all five conditions are true.
        "is a spec signal with the outcome `blocked`",
        "The issue has `expedite`, or it is the issue for a red `main` (G28).",
        "The signal names another repository as the place of the cause",
        "The signal gives a run id, a job id and log lines.",
        "they have a module path of a crate, and that crate is in the other repository",
        "every change in `<target>` that it can name weakens a test, a threshold or a timeout",
        "Search the closed issues too, and name each closed issue that had the same symptom.",
        "The issue needs no payment, no paid run, no tag and no change of product direction.",
        // The text of the new issue.
        "It does not give a hypothesis as a fact.",
        "`The cause is NOT proved. No one read the code of <owner>/<repo> for this.`",
        "each hypothesis of the signal as a list item that starts with `Hypothesis:`",
        "`If the evidence shows that the cause is not in <owner>/<repo>, say so with the evidence and stop with blocked.`",
        "`Waits for: none`, alone on its line",
        "`stage:spec`, `agent:claude` and the priority label of the waiting issue (`p2` when it has none)",
        "Add `expedite` only when the waiting issue has `expedite`.",
        "one line `Waits for: <owner>/<repo>#<number>`, alone on its line",
        "Post one comment on the waiting issue",
        // Branch: the log lines are not from code of the other repository.
        "Log lines that come only from code of `<target>` do not count.",
        // Branch: a change in the target that weakens nothing, or a signal that rules out nothing.
        "When the signal names a change in `<target>` that weakens nothing, this rule does not apply",
        "A signal that says nothing about a change in `<target>` does not count.",
        // Branch: another false condition.
        "When one of them is false, do not use this rule: the item goes to the desk as before",
        // Branch: an open issue already covers the symptom.
        "when an open issue of step 4 covers the symptom, open no new issue, and do steps 8 to 10 with its number",
        // Branch: the issue cannot be created.
        "When the issue cannot be created (HTTP 403 or 404), open the `decision` item as before (G57)",
        // Branch: G79 or G108 already opened an issue in this run.
        "At most 1 new issue in one run, counted together with G79 and G108",
        "open none under this rule",
        "Post no comment there.",
        "Do not change a test, a threshold or a timeout of `<target>` under this rule.",
        "Never start a paid run, dispatch a workflow, change a pin or push a tag under this rule.",
        // Branch: the stored prompt does not have the sentence.
        "Without that sentence, G109 does not run: keep the old path, and send the item to the desk as a `中控可決定` item",
    ] {
        assert!(rule.contains(text), "G109 does not say: {text}");
    }
    // G79 and G108 send the case to G109 before the desk.
    let g79 = rule_of(
        &main,
        "### A cause in another repository that a spec signal proves (G79)",
    );
    assert!(g79.contains("When G108 does not apply either, test G109 (below)"));
    let g108 = rule_of(
        &decisions,
        "### A cause in another repository that a `blocked` signal proves with the code at a release tag (G108)",
    );
    assert!(g108.contains("goes to the desk, test G109 (below)."));
    assert!(main.contains("Another exception: G109 (below)"));
    assert!(main.contains("(G109, below)"));
    assert!(decisions.contains("G102, G106, G108 or G109) whose checks pass"));
    assert!(main.len() < 240_000, "SKILL.md has {} bytes", main.len());
    // The prompt has the sentence, the create list, the label list and the core line.
    assert!(prompt.contains("Under G109 of the skill only:"));
    assert!(prompt.contains("push no tag. Under G109 of the skill only:"));
    assert!(prompt.contains("G78, G79, G85, G98, G102, G108 or G109 below)"));
    assert!(prompt.contains("G99, G100, G102, G105, G106, G108 or G109 above), merge"));
    assert!(prompt.contains(
        "- faberline/core: read only. No writes, except the one G79, G108 or G109 issue above."
    ));
    assert!(prompt.contains(
        "(at most 1 new issue in one run, counted together with G79 and G108); under G109, make no other write in the other repository"
    ));
    assert!(prompt.contains("Since faberline/aw#875"));
    assert!(prompt.contains("Without them, G109 does not run: the supervisor keeps the old path"));
}

#[test]
fn g110_lets_the_desk_decide_a_change_that_an_earlier_owner_answer_picked() {
    // faberline/aw#890.
    let main = read("SKILL.md");
    let rule = rule_of(
        &main,
        "### A change of acceptance text that an earlier owner answer already picked (G110)",
    );
    for text in [
        "`類型：中控可決定`, and not `類型：需要使用者`",
        "closed aw `decision` issue",
        "the link and a quote of the owner's words",
        "shows that the change matches the answer",
        "when the change goes against the earlier answer, when the answer does not cover it",
        "It adds no write.",
        "The routine prompt needs no new line.",
    ] {
        assert!(rule.contains(text), "G110 does not say: {text}");
    }
    assert!(main.contains("(G110, below)"));
}
