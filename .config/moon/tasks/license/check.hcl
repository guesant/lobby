tasks = {
  "license-check" = {
    script = "bash .config/lima/guest-task.sh license:check"
    options = {
      cache = false
    }
  }
}
