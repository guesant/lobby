tasks = {
  "security-check" = {
    script = "bash .config/lima/guest-task.sh security:check"
    options = {
      cache = false
    }
  }
}
