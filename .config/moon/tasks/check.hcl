tasks = {
  "check" = {
    script = "bash .config/quality/record.sh check.log bash .config/quality/check.sh"
    options = {
      cache = false
    }
  }
}
