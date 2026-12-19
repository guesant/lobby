<?php

declare(strict_types=1);

use PhpCsFixer\Config;
use PhpCsFixer\Finder;
use PhpCsFixer\Runner\Parallel\ParallelConfigFactory;

ini_set('memory_limit', '512M');

$root = __DIR__;
$finder = (new Finder())
    ->in([
        $root . '/config',
        $root . '/src',
        $root . '/tests',
    ])
    ->exclude(['_generated', '_output'])
    ->append([
        $root . '/.php-cs-fixer.php',
        $root . '/composer-dependency-analyser.php',
        $root . '/public/index.php',
        $root . '/rector.php',
        $root . '/yii',
    ]);

return (new Config())
    ->setCacheFile(__DIR__ . '/runtime/cache/.php-cs-fixer.cache')
    ->setParallelConfig(ParallelConfigFactory::detect())
    ->setRules([
        '@PER-CS' => true,
        'no_unused_imports' => true,
    ])
    ->setFinder($finder);
