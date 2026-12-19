tasks = {
  "lint-check" = {
    script = "bash .config/lima/guest-task.sh lint:check"
    options = {
      cache = false
    }
  }
}
