<?php

define('DB_NAME', getenv('WORDPRESS_DB_NAME') ?: 'wordpress');
define('DB_USER', getenv('WORDPRESS_DB_USER') ?: 'wpuser');
define('DB_PASSWORD', getenv('WORDPRESS_DB_PASSWORD') ?: 'change-me');
define('DB_HOST', getenv('WORDPRESS_DB_HOST') ?: '192.168.100.11:3306');

define('DB_CHARSET', 'utf8');
define('DB_COLLATE', '');

define('AUTH_KEY',         getenv('WORDPRESS_AUTH_KEY') ?: 'change-me');
define('SECURE_AUTH_KEY',  getenv('WORDPRESS_SECURE_AUTH_KEY') ?: 'change-me');
define('LOGGED_IN_KEY',    getenv('WORDPRESS_LOGGED_IN_KEY') ?: 'change-me');
define('NONCE_KEY',        getenv('WORDPRESS_NONCE_KEY') ?: 'change-me');
define('AUTH_SALT',        getenv('WORDPRESS_AUTH_SALT') ?: 'change-me');
define('SECURE_AUTH_SALT', getenv('WORDPRESS_SECURE_AUTH_SALT') ?: 'change-me');
define('LOGGED_IN_SALT',   getenv('WORDPRESS_LOGGED_IN_SALT') ?: 'change-me');
define('NONCE_SALT',       getenv('WORDPRESS_NONCE_SALT') ?: 'change-me');

$table_prefix = getenv('WORDPRESS_TABLE_PREFIX') ?: 'wp_';

define('WP_DEBUG', filter_var(getenv('WORDPRESS_DEBUG') ?: false, FILTER_VALIDATE_BOOLEAN));

if (getenv('WORDPRESS_CONFIG_EXTRA')) {
    eval(getenv('WORDPRESS_CONFIG_EXTRA'));
}

if (!defined('ABSPATH')) {
    define('ABSPATH', __DIR__ . '/');
}

if (
    isset($_SERVER['HTTP_X_FORWARDED_PROTO']) &&
    $_SERVER['HTTP_X_FORWARDED_PROTO'] === 'https'
) {
    $_SERVER['HTTPS'] = 'on';
}

if (getenv('WORDPRESS_HOME')) {
    define('WP_HOME', getenv('WORDPRESS_HOME'));
}

if (getenv('WORDPRESS_SITEURL')) {
    define('WP_SITEURL', getenv('WORDPRESS_SITEURL'));
}

// Force HTTPS in admin and enforce SSL everywhere
if (getenv('WORDPRESS_HOME') && strpos(getenv('WORDPRESS_HOME'), 'https') === 0) {
    define('FORCE_SSL_ADMIN', true);
    define('FORCE_SSL_LOGIN', true);
    if (isset($_SERVER['HTTP_X_FORWARDED_PROTO']) && $_SERVER['HTTP_X_FORWARDED_PROTO'] === 'https') {
        $_SERVER['HTTPS'] = 'on';
    }
    // Stale non-Secure cookies from an old HTTP install can keep admin/toolbar on http URLs in normal Chrome.
    if (!headers_sent()) {
        ini_set('session.cookie_secure', '1');
        ini_set('session.cookie_httponly', '1');
    }
}


require_once ABSPATH . 'wp-settings.php';
