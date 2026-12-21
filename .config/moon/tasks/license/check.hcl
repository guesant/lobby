tasks = {
  "license-check" = {
    script = "bash .config/license/headers.sh check"
    options = {
      cache = false
    }
  }
  "license-apply" = {
    command = ["bash", ".config/license/headers.sh", "apply"]
    options = {
      cache   = false
      runInCI = false
    }
  }
}
