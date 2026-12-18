<?php

/**
 * @file
 * Installs Drupal non-interactively into the database from settings.php.
 *
 * Drush 15 has no site:install, and core's "dr install" only installs into a
 * new SQLite database, so the test calls the installer directly. Run it from
 * the Drupal root: php install.php <profile> <admin-password>.
 */

$profile = $argv[1] ?? 'standard';
$password = $argv[2] ?? 'admin';

// As in core/install.php: settings.php must see that the installer runs, so
// Wodby's settings leave out services of modules that are not installed yet.
define('MAINTENANCE_MODE', 'install');

$class_loader = require 'autoload.php';
require_once 'core/includes/install.core.inc';

install_drupal($class_loader, [
  'interactive' => FALSE,
  'parameters' => [
    'profile' => $profile,
    'langcode' => 'en',
  ],
  'forms' => [
    'install_configure_form' => [
      'site_name' => 'Drupal',
      'site_mail' => 'admin@example.com',
      'account' => [
        'name' => 'admin',
        'mail' => 'admin@example.com',
        'pass' => [
          'pass1' => $password,
          'pass2' => $password,
        ],
      ],
      'enable_update_status_module' => NULL,
      'enable_update_status_emails' => NULL,
    ],
  ],
]);
