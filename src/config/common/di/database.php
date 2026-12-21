<?php

declare(strict_types=1);

use Yiisoft\Db\Cache\SchemaCache;
use Yiisoft\Db\Connection\ConnectionInterface;
use Yiisoft\Db\Pgsql\Connection;
use Yiisoft\Db\Pgsql\Driver;
use Yiisoft\Db\Pgsql\Dsn;
use Yiisoft\Definitions\Reference;

return [
    ConnectionInterface::class => [
        'class' => Connection::class,
        '__construct()' => [
            'driver' => Reference::to(Driver::class),
            'schemaCache' => Reference::to(SchemaCache::class),
        ],
    ],
    Driver::class => static function (): Driver {
        $passwordFile = getenv('POSTGRES_PASSWORD_FILE');
        if ($passwordFile !== false && $passwordFile !== '') {
            if (!is_readable($passwordFile)) {
                throw new RuntimeException('Cannot read the PostgreSQL password file.');
            }
            $password = file_get_contents($passwordFile);
            if ($password !== false) {
                $password = rtrim($password, "\r\n");
            }
        } else {
            $password = getenv('POSTGRES_PASSWORD');
        }

        if ($password === false || $password === '') {
            throw new RuntimeException('Configure POSTGRES_PASSWORD or POSTGRES_PASSWORD_FILE to use PostgreSQL.');
        }

        return new Driver(
            new Dsn(
                host: getenv('DB_HOST') ?: '127.0.0.1',
                databaseName: getenv('POSTGRES_DB') ?: 'lobby',
                port: getenv('DB_PORT') ?: '5432',
            ),
            getenv('POSTGRES_USER') ?: 'lobby',
            $password,
        );
    },
];
