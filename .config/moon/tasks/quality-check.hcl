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
    script = "bash .config/quality/record.sh check.log bash .config/quality/code.sh code:check --without-php --skip-renovate"
    options = {
      cache = false
    }
  }
  "php-version-check" = {
    script = "bash .config/tasks/yii.sh version:check"
    options = {
      cache = false
    }
  }
  "yii-install-check-dependencies" = {
    script = "bash .config/tasks/yii.sh install"
    options = {
      cache    = false
      priority = "high"
    }
  }
  "yii-lint-check" = {
    script = "bash .config/tasks/yii.sh lint --use-installed"
    deps = [
      "unified:yii-install-check-dependencies",
    ]
    options = {
      cache = false
    }
  }
  "yii-format-check" = {
    script = "bash .config/tasks/yii.sh format:check --use-installed"
    deps = [
      "unified:yii-install-check-dependencies",
    ]
    options = {
      cache = false
    }
  }
}
