//! What the patrol needs from the outside.

use super::facts::RepoFacts;

/// A repository that cannot be read: the text names the call that failed.
pub type ReadError = String;

pub trait DeskSource {
    /// The facts of `owner/name`. `Err` names the GitHub call that failed.
    fn facts(&self, repo: &str) -> Result<RepoFacts, ReadError>;
}

/// What `aw desk advisories` needs from the outside. It only reads.
pub trait AdvisorySource {
    /// The failed jobs of the newest run of each workflow on the default
    /// branch, with their logs.
    fn audit(&self, repo: &str) -> Result<super::advisories::AuditRead, ReadError>;
    /// The `Cargo.lock` files of the default branch and the open issues.
    fn holdings(&self, repo: &str) -> Result<super::advisories::Holdings, ReadError>;
}
