tasks = {
  "lint-check" = {
    script = "bash .config/quality/code.sh lint:check"
    options = {
      cache = false
    }
  }
}
