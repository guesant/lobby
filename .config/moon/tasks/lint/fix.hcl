tasks = {
  "lint-fix" = {
    script = "bash .config/lima/guest-task.sh lint:fix"
    options = {
      cache = false
    }
  }
}
