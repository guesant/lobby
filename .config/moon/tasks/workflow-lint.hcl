tasks = {
  "validate-renovate" = {
    script = "bash .config/github/workflow-lint.sh --renovate-only"
    options = {
      cache    = false
      priority = "high"
    }
  }
  "workflow-lint" = {
    script = "bash .config/github/workflow-lint.sh"
    options = {
      cache = false
    }
  }
}
