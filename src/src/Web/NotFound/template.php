<?php

declare(strict_types=1);

use Yiisoft\Html\Html;

/**
 * @var Yiisoft\View\WebView $this
 * @var \App\Shared\ApplicationParams $applicationParams
 * @var Yiisoft\Router\UrlGeneratorInterface $urlGenerator
 * @var Yiisoft\Router\CurrentRoute $currentRoute
 */

$this->setTitle('404');
?>

<div class="text-center">
    <h1 class="display-4 fw-semibold">
        404
    </h1>

    <p class="lead">
        The page
        <strong><?= Html::encode($currentRoute->getUri()?->getPath() ?? 'unknown') ?></strong>
        not found.
    </p>

    <p class="text-body-secondary">
        The above error occurred while the Web server was processing your request.<br/>
        Please contact us if you think this is a server error. Thank you.
    </p>

    <p class="mb-0">
        <a class="btn btn-primary" href="<?= $urlGenerator->generate('home') ?>">Go Back Home</a>
    </p>
</div>
