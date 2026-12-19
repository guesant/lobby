tasks = {
  "verify-artifact" = {
    script = "bash .config/lima/guest-task.sh verify-artifact"
    options = {
      cache = false
    }
  }
}
