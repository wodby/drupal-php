#!/usr/bin/env bash

# TODO: test sites.php entries

set -e

if [[ -n "${DEBUG}" ]]; then
  set -x
fi

# Drush 15 runs only through core's dr command and has no requirements or
# path status output, so these checks read the values from Drupal directly.
check_rq() {
  echo "Checking requirement: ${1} must be ${2}"
  TITLE="${1}" dr php:eval '
    foreach (\Drupal::service("system.manager")->listRequirements() as $requirement) {
      if (strip_tags((string) ($requirement["title"] ?? "")) === getenv("TITLE")) {
        $value = $requirement["value"] ?? "";
        if (is_array($value)) {
          $value = \Drupal::service("renderer")->renderInIsolation($value);
        }
        echo strip_tags((string) $value), PHP_EOL;
      }
    }' | grep -q "${2}"
  echo "OK"
}

check_path() {
  echo "Checking path: ${1} must be ${3}"
  [[ "$(dr php:eval "${2}")" == "${3}" ]]
  echo "OK"
}

run_action() {
  make "${@}" -f /usr/local/bin/actions.mk
}

echo -n "Checking environment variables... "
env | grep -q ^DOCROOT_SUBDIR=
env | grep -q ^DRUPAL_VERSION=
env | grep -q ^DRUPAL_SITE=
echo "OK"

if [[ -n "${DOCROOT_SUBDIR}" ]]; then
  DRUPAL_ROOT="${APP_ROOT}/${DOCROOT_SUBDIR}"
else
  DRUPAL_ROOT="${APP_ROOT}"
fi

FILES_ARCHIVE_URL="https://s3.amazonaws.com/wodby-sample-files/drupal-php-import-test/files.tar.gz"
GIT_URL="https://github.com/drupal/recommended-project"

make git-clone url="${GIT_URL}" -f /usr/local/bin/actions.mk
# Get latest stable drupal 12 tag.
latest_ver=$(git show-ref --tags | grep -P -o '(?<=refs/tags/)12\.[0-9]+\.[0-9]+$' | sort -rV | head -n1)
make git-checkout target="${latest_ver}" -f /usr/local/bin/actions.mk

COMPOSER_MEMORY_LIMIT=-1 composer install -n
# Drush 13 conflicts with Drupal 12 and Drush 15 is still a release candidate.
# Its code generator supports Symfony 8 only on the 4.x development branch, and
# the redis module supports Drupal 12 only in its 2.x beta.
composer require drush/drush:^15@RC chi-teck/drupal-code-generator:4.x-dev@dev
composer require drupal/redis:^2@beta

echo -n "Checking Argon2id password hashing... "
php -r 'exit(defined("PASSWORD_ARGON2ID") ? 0 : 1);'
echo "OK"

echo -n "Checking dr... "
dr --version
echo "OK"

cd "${DRUPAL_ROOT}"

run_action files-import source="${FILES_ARCHIVE_URL}"
run_action init-drupal

# Drush 15 has no site:install, so install into the database from settings.php.
php /usr/local/bin/drupal-install.php standard

# Comment out redis settings before enabling the module.
sed -i "s#^\$wodby\['redis'\]#//&#" "${CONF_DIR}/wodby.settings.php"
dr ex:install redis --quiet
sed -i "s#^//\(\$wodby\['redis'\]\)#\1#" "${CONF_DIR}/wodby.settings.php"
check_rq "Redis" "Connected"

run_action cache-clear target=render
run_action cache-clear
run_action cache-rebuild
run_action user-login WODBY_PRIMARY_URL="${WODBY_URL_PRIMARY}" | grep -q "^http://${WODBY_HOST_PRIMARY}/user/reset/"
dr --url="${WODBY_URL_PRIMARY}" system:cron
dr updatedb --no-interaction

check_path "root" 'echo DRUPAL_ROOT;' "${DRUPAL_ROOT}"
check_path "site" 'echo \Drupal::getContainer()->getParameter("site.path");' "sites/${DRUPAL_SITE}"
check_path "files" 'echo \Drupal\Core\StreamWrapper\PublicStream::basePath();' "sites/${DRUPAL_SITE}/files"
check_path "private" 'echo \Drupal\Core\Site\Settings::get("file_private_path");' "${FILES_DIR}/private"
check_path "temp" 'echo \Drupal::service("file_system")->getTempDirectory();' "/tmp"

check_rq "Trusted Host Settings" "Enabled"
check_rq "File system" "Writable"
check_rq "Configuration files" "Protected"

echo -n "Checking imported files... "
curl -s -I -H "host: ${WODBY_HOST_PRIMARY}" "nginx/sites/default/files/logo.png" | grep -q "200 OK"
echo "OK"

echo -n "Checking requests wait for the installation to finish... "
# Drupal's sql:query refuses ";", which serialized values contain.
echo "UPDATE key_value SET value = 's:5:\"batch\";' WHERE collection = 'state' AND name = 'install_task'" | $(dr sql:connect)
curl -s -o /dev/null -w '%{http_code}' -H "host: ${WODBY_HOST_PRIMARY}" "nginx" | grep -q 503
[[ "$(curl -s -o /dev/null -w '%{http_code}' -H "host: ${WODBY_HOST_PRIMARY}" "nginx/core/install.php")" != 503 ]]
echo "UPDATE key_value SET value = 's:4:\"done\";' WHERE collection = 'state' AND name = 'install_task'" | $(dr sql:connect)
echo "OK"

echo -n "Checking Drupal homepage... "
curl -s -H "host: ${WODBY_HOST_PRIMARY}" "nginx" | grep -q "Drupal ${DRUPAL_VERSION} (https://www.drupal.org)"
echo "OK"
