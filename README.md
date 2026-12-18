# PHP (FPM) for Drupal Docker Container Image

[![Build Status](https://github.com/wodby/drupal-php/workflows/Build%20docker%20image/badge.svg)](https://github.com/wodby/drupal-php/actions)
[![Docker Pulls](https://img.shields.io/docker/pulls/wodby/drupal-php.svg)](https://hub.docker.com/r/wodby/drupal-php)
[![Docker Stars](https://img.shields.io/docker/stars/wodby/drupal-php.svg)](https://hub.docker.com/r/wodby/drupal-php)

## Docker Images

Use image revision tags such as `wodby/drupal-php:8.5-rN` to select a Wodby image revision.
Major and minor tags use the repository release number, starting at `r0`. Full-version tags such as
`wodby/drupal-php:8.5.10-r0` start at `r0` for each exact upstream version.
Every published versioned revision tag has a matching annotated Git tag pointing to its release commit.
Existing tags remain available after support for their major or minor version ends.
See [release tags](https://github.com/wodby/drupal-php/tags) for available revisions and the [image revision policy](https://github.com/wodby/images#image-revisions) for upgrade guidance.
Previously published image tags remain available.

Overview:

- All images are based on Alpine Linux
- Base image: [wodby/php](https://github.com/wodby/php)
- [GitHub actions builds](https://github.com/wodby/drupal-php/actions)
- [Docker Hub](https://hub.docker.com/r/wodby/drupal-php)

Supported tags and respective `Dockerxfile` links:

- `8.5`, `8`, `latest`  [_(Dockerfile)_]
- `8.4` [_(Dockerfile)_]
- `8.3` [_(Dockerfile)_]
- `8.2` [_(Dockerfile)_]
- `8.5-dev`, `8-dev`, `dev` [_(Dockerfile)_]
- `8.4-dev` [_(Dockerfile)_]
- `8.3-dev` [_(Dockerfile)_]
- `8.2-dev` [_(Dockerfile)_]
- `8.5-dev-macos`, `8-dev-macos`, `dev-macos` [_(Dockerfile)_]
- `8.4-dev-macos` [_(Dockerfile)_]
- `8.3-dev-macos` [_(Dockerfile)_]
- `8.2-dev-macos` [_(Dockerfile)_]

See [wodby/php](https://github.com/wodby/php) for the exact PHP version

All images built for `linux/amd64` and `linux/arm64`

## Environment Variables

| Variable                         | Default Value | Description                                                                     |
|----------------------------------|---------------|---------------------------------------------------------------------------------|
| `DRUPAL_REVERSE_PROXY_ADDRESSES` |               |                                                                                 |
| `DRUPAL_PHP_STORAGE_DIR`         |               | Sets the default storage dir for generated PHP code (i.e. Twig)                 |
| `PHP_OUTPUT_BUFFERING`           | `16384`       |                                                                                 |
| `PHP_REALPATH_CACHE_TTL`         | `3600`        |                                                                                 |
| `DRUPAL_VERSION`                 |               |                                                                                 |
| `DRUPAL7_INSTALL_GLOBAL_DRUSH`   |               | Installs global drush 7.* during entrypoint, works only with `DRUPAL_VERSION=7` |

See [wodby/php](https://github.com/wodby/php) for all variables

## Orchestration Actions

Usage:
```
make COMMAND [params ...]

commands:
    git-checkout target [ is_hash]
    drush-import source
    init-drupal
    cache-clear target
    cache-rebuild
    drush8-alias
    drush9-alias
    user-login

default params values:
    target all
    is_hash 0
```

See [wodby/php](https://github.com/wodby/php) for all actions

## Drupal 12 and Drush 15

Drupal 12 requires PHP 8.5 and Drush 15. Drush 15 has no `drush` command: its
commands run through Drupal's `dr` command (`vendor/bin/dr`), and they need a
full URL such as `--url=https://example.com` to build links or pick a
multisite site. With `DRUPAL_VERSION=12`, the image's `cache-clear`,
`cache-rebuild` and `user-login` actions call `dr`. Drush 15 has no
`site:install`: install a site with the web installer.

## HTML5 form validation

For Drupal 11, generated settings explicitly enable HTML5 form validation unless
the application already sets `enable_html5_validation`. To test with browser
validation disabled before upgrading, set `$settings['enable_html5_validation'] = FALSE;`
in `settings.php`.

Drupal still reports an upgrade warning when this setting is `TRUE`. Test custom
forms and conditionally required fields before disabling it. See the
[Drupal change record](https://www.drupal.org/node/3537128).

For Drupal 12, generated settings leave `enable_html5_validation` unset, so Drupal's
default applies and browser validation is disabled.

## Aggregate file permissions

At startup and after files imports, the image prepares `${FILES_DIR}/public/css` and
`${FILES_DIR}/public/js` with ownership `www-data:www-data` and mode `0775`. This allows
PHP-FPM to create aggregates and the `wodby` user running Drush to delete them during
cache rebuilds, including when an import supplied directories with mode `0755`.

Only these two directories are adjusted; existing files and other upload directories
retain their permissions. Custom symlinked directories and a separately configured
Drupal `file_assets_path` remain the application's responsibility. Explicit Drupal
permission overrides can still affect directories recreated by Drupal.

## Complete Drupal Stack

See [wodby/docker4drupal](https://github.com/wodby/docker4drupal)

[_(Dockerfile)_]: https://github.com/wodby/drupal-php/tree/master/Dockerfile

[Drupal Console Launcher]: https://drupalconsole.com

## Building with pinned base images

Build with the Makefile to use the base image digests in `base-images.mk`. Local
builds and CI resolve the same version and variant to the same multi-platform
image. A version without a pin fails before the build starts.

When adding a supported base version or variant, add its image index digest to
`base-images.mk`. For a custom build, override `BASE_IMAGE` with a complete
`repository:tag@sha256:...` reference.

### Workspace preparation and Git

With `WODBY_WORKSPACE=1`, initialization creates `settings.php` from
`default.settings.php` when it's missing, and appends the Wodby include when the file
doesn't have one. The include is skipped when Wodby's settings file doesn't exist,
so the file keeps working elsewhere and you can commit it:

```php
$wodbyConfig = (getenv('CONF_DIR') ?: '/var/www/conf') . '/wodby.settings.php';
if (is_file($wodbyConfig)) {
    include $wodbyConfig;
}
```

A tracked `settings.php` shows the include as a change to commit. Settings that
already mention `wodby.settings.php` are left unchanged. Multisite projects get the
equivalent `wodby.sites.php` include in `sites/sites.php`.

Initialization checks every path before changing the checkout. It never changes
files outside the checkout. It replaces the site's `files` directory with a link to
the files volume, so that directory must be ignored by Git and not tracked; ignoring
an already tracked path alone is insufficient. Retry preparation after fixing the
reported path. Standard initialization retains its existing behavior. Dependency
managers and project scripts can still change source files; inspect the Git diff
before committing. Inherited workspace support requires a PHP base image that
declares workspace contract version 1.
