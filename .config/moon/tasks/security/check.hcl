tasks = {
  "security-check" = {
    script = "true"
    deps = [
      "unified:scan-gitleaks",
      "unified:scan-osv",
      "unified:scan-trivy",
      "unified:scan-semgrep",
    ]
    options = {
      cache = false
    }
  }
  "scan-gitleaks" = {
    script = "bash .config/quality/security.sh gitleaks"
    options = {
      cache = false
    }
  }
  "scan-osv" = {
    script = "bash .config/quality/security.sh osv"
    options = {
      cache = false
    }
  }
  "scan-trivy" = {
    script = "bash .config/quality/security.sh trivy"
    options = {
      cache    = false
      priority = "high"
    }
  }
  "scan-semgrep" = {
    script = "bash .config/quality/security.sh semgrep"
    options = {
      cache    = false
      priority = "high"
    }
  }
}
