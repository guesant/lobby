<?php

declare(strict_types=1);

use App\Shared\ApplicationParams;
use Yiisoft\View\WebView;

/**
 * @var WebView $this
 * @var ApplicationParams $applicationParams
 */

$this->setTitle($applicationParams->name);
?>

<div class="text-center">
    <h1 class="display-4 fw-semibold">Hello!</h1>

    <p class="lead text-body-secondary">Let's start something great with <strong>Yii3</strong>!</p>

    <p class="mb-0">
        <a class="btn btn-primary" href="https://yiisoft.github.io/docs/" target="_blank" rel="noopener">
            Don't forget to check the guide.
        </a>
    </p>
</div>
