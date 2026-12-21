tasks = {
  "lint-fix" = {
    script = "bash .config/quality/code.sh lint:fix"
    options = {
      cache = false
    }
  }
}
