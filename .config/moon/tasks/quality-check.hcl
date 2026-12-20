tasks = {
  "quality-check" = {
    script = "true"
    deps = [
      "unified:infrastructure-code-check",
      "unified:license-check",
      "unified:verify",
      "unified:yii-lint-check",
      "unified:yii-format-check",
    ]
    options = {
      cache = false
    }
  }
  "infrastructure-code-check" = {
    script = "bash .config/lima/guest-task.sh infrastructure-code-check"
    options = {
      cache = false
    }
  }
  "yii-install-check-dependencies" = {
    script = "bash .config/lima/yii.sh install"
    options = {
      cache    = false
      priority = "high"
    }
  }
  "yii-lint-check" = {
    script = "bash .config/lima/yii.sh lint --use-installed"
    deps = [
      "unified:yii-install-check-dependencies",
    ]
    options = {
      cache = false
    }
  }
  "yii-format-check" = {
    script = "bash .config/lima/yii.sh format:check --use-installed"
    deps = [
      "unified:yii-install-check-dependencies",
    ]
    options = {
      cache = false
    }
  }
}
