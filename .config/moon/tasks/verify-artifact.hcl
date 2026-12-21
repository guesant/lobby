tasks = {
  "verify-artifact" = {
    script = "bash tools/release/run.sh verify-artifact"
    options = {
      cache = false
    }
  }
}
