///|
/// Structured cross-platform capability error taxonomy (`native + js`).
#derive(Eq, Debug)
pub(all) suberror CapError {
  Unsupported(String)
  PermissionDenied(String)
  Cancelled(String)
  InvalidArgument(String)
  QuotaExceeded(String)
  NotFound(String)
  Timeout(String)
  Io(String)
}

///|
/// Return the canonical snake_case wire code for `self`.
pub fn CapError::code(self : CapError) -> String {
  match self {
    Unsupported(_) => "unsupported"
    PermissionDenied(_) => "permission_denied"
    Cancelled(_) => "cancelled"
    InvalidArgument(_) => "invalid_argument"
    QuotaExceeded(_) => "quota_exceeded"
    NotFound(_) => "not_found"
    Timeout(_) => "timeout"
    Io(_) => "io"
  }
}

///|
/// Return the human-readable detail message carried by `self`.
pub fn CapError::message(self : CapError) -> String {
  match self {
    Unsupported(msg)
    | PermissionDenied(msg)
    | Cancelled(msg)
    | InvalidArgument(msg)
    | QuotaExceeded(msg)
    | NotFound(msg)
    | Timeout(msg)
    | Io(msg) => msg
  }
}

///|
pub fn CapError::to_string(self : CapError) -> String {
  "\{self.code()}: \{self.message()}"
}

///|
pub impl Show for CapError with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Host permission prompt policy shared across capability entrypoints.
#derive(Eq, Debug)
pub(all) enum PermissionPolicy {
  CheckOnly
  PromptIfNeeded
  PromptOrGuide
}
