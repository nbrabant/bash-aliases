# Skill: onboard-prestashop-project

Scaffold the full Docker infrastructure for a new PrestaShop project, following the Agencetourix stack used across projects (Traefik + Nginx + PHP-FPM + PHP-CLI + MariaDB + Node + CS-Fixer + Blackfire, with optional MailDev, MJML, and Playwright).

## Trigger

User types `/onboard-prestashop-project` or asks to scaffold / set up / onboard a new PrestaShop project with Docker.

---

## Step 1 — Gather information

Ask the user for **all** of the following before generating anything. Do not proceed until every answer is provided.

1. **Project slug** — short lowercase identifier, no spaces (e.g. `madeco`). Used as DB name, DB user, service container names, and local domain prefix.
2. **Project display name** — human-readable store name (e.g. `Madeco`). Used as `PS_SHOP_NAME` in the DB init.
3. **Admin folder name** — the PrestaShop back-office directory (e.g. `bo-boutique`, `admin`, `backoffice`).
4. **DB table prefix** — PrestaShop table prefix (e.g. `mdc_`).
5. **Themes** — list of theme names and their `_dev` asset paths. For each theme, ask:
   - Theme directory name under `themes/` (e.g. `classic-rocket`, `madeco`)
   - Path to its `_dev` folder for `npm ci / run build` (e.g. `themes/classic-rocket/_dev`)
   If there are no custom themes yet, the user can answer `none` and asset targets will be omitted.
6. **Nginx image fallback proxy hostname** — the upstream host used in the `@image_fallback` block for product images (e.g. `pp.madeco.lagencetourix.com`). Answer `none` to omit the fallback block entirely.
7. **Optional services to include** (yes / no for each):
   - **MailDev** — local mail catcher
   - **MJML** — email template compiler; if yes, ask for the MJML version (default: `4.15.3`)
   - **Playwright** — e2e test stack (`docker-compose.test.yml`)
8. **PHP version** — default `8.1`
9. **MariaDB version** — default `10.5.26`
10. **Node version** — default `14.15.1-alpine3.12`
11. **PHP CS Fixer version** — default `3.4.0`
12. **Remote data source for `data:synchronize`** — used to refresh and anonymize the local DB from production. Ask for:
    - SSH target, e.g. `deploy@prod.<SLUG>.com`. Answer `none` to omit the `data:synchronize` task (and its sub-tasks) entirely.
    - Remote dump command — the shell command run over SSH that writes a SQL dump to stdout. Default assumes a Docker-based prod stack mirroring this one: `docker compose exec -T mysql mysqldump -u<DB_USER> -p<DB_PASSWORD> <DB_NAME>`. Confirm or override with the user's actual prod setup.
    - Remote media/images path to rsync into `./img/` (e.g. `/var/www/html/img`), or `none` to skip image sync.

---

## Step 2 — Derive values

From the answers, compute:

- `SLUG` = the project slug (e.g. `madeco`)
- `SLUG_UPPER` = slug uppercased (e.g. `MADECO`) — used as env var prefix in MySQL init
- `LOCAL_DOMAIN` = `www.<SLUG>.local`
- `MAIL_DOMAIN` = `mail.<SLUG>.local`
- `TRAEFIK_DOMAIN` = `traefik.<SLUG>.local`
- `DB_USER` = `<SLUG>`
- `DB_PASSWORD` = `<SLUG>`
- `DB_NAME` = `<SLUG>`
- `CLI_SERVICE` = `cli`
- Admin URL = `https://<LOCAL_DOMAIN>/<ADMIN_FOLDER>/`
- `REMOTE_SSH_HOST`, `REMOTE_DUMP_CMD`, `REMOTE_IMG_PATH` = taken directly from the answers to question 12

---

## Step 3 — Generate files

Run all Write tool calls in parallel where possible. Every file path is relative to the project root.

### 3.1 — `docker-compose.yml`

```yaml
services:
    traefik:
        image: traefik:v2.11
        command: --api.insecure=true --providers.docker
        ports:
            - "80:80"
            - "443:443"
            - "8080:8080"
        volumes:
            - /var/run/docker.sock:/var/run/docker.sock
            - ./docker/traefik/traefik.yml:/etc/traefik/traefik.yml:ro
            - ./docker/traefik/config.yml:/etc/traefik/config.yml:ro
            - ./docker/traefik/certs:/etc/certs:ro
        labels:
            - "traefik.enable=true"
            - "traefik.http.routers.traefik=true"
        logging:
            options:
                max-size: "1m"

    mysql:
        image: mariadb:<MARIADB_VERSION>
        environment:
            MYSQL_ROOT_PASSWORD: root
            <SLUG_UPPER>_DB_USER: <DB_USER>
            <SLUG_UPPER>_DB_PASSWORD: <DB_PASSWORD>
            <SLUG_UPPER>_DB_DATABASE: <DB_NAME>
        ports:
            - "3306:3306"
        volumes:
            - db:/var/lib/mysql
            - ./docker/mysql/app.cnf:/etc/mysql/conf.d/app.cnf
            - ./docker/mysql/init.sh:/docker-entrypoint-initdb.d/init.sh
            - ./docker/mysql/dump.sql:/dump/dump.sql
        logging:
            options:
                max-size: "1m"

    nginx:
        build:
            context: ./docker/nginx
            dockerfile: ./Dockerfile
        depends_on:
            - php-fpm
        volumes:
            - ./:/var/www/html
        labels:
            - "traefik.enable=true"
            - "traefik.http.middlewares.nginx_<SLUG>.headers.customrequestheaders.X-Forwarded-Server=<LOCAL_DOMAIN>"
            - "traefik.http.routers.nginx_<SLUG>.tls=true"
            - "traefik.http.routers.nginx_<SLUG>.rule=Host(`<LOCAL_DOMAIN>`)"
            - "traefik.http.routers.nginx_<SLUG>.middlewares=nginx_<SLUG>"
        logging:
            options:
                max-size: "1m"

    php-fpm:
        build:
            context: ./docker/php-fpm
            dockerfile: ./Dockerfile
        extra_hosts:
            - "host.docker.internal:host-gateway"
        volumes:
            - ./:/var/www/html
            - /var/www/html/var/cache
        environment:
            DB_USER: <DB_USER>
            DB_PASSWORD: <DB_PASSWORD>
            DB_NAME: <DB_NAME>
            DB_PREFIX: <DB_PREFIX>
            FORCE_DEV_MODE: 1
        logging:
            options:
                max-size: "1m"

    cli:
        build:
            context: ./docker/php-cli
            dockerfile: ./Dockerfile
        volumes:
            - ./:/var/www/html
            - /var/www/html/var/cache
        working_dir: /var/www/html
        environment:
            DB_USER: <DB_USER>
            DB_PASSWORD: <DB_PASSWORD>
            DB_NAME: <DB_NAME>
            DB_PREFIX: <DB_PREFIX>
            FORCE_DEV_MODE: 1
        logging:
            options:
                max-size: "1m"

    # MailDev block — include only if MailDev is yes:
    maildev:
        image: maildev/maildev
        labels:
            - "traefik.enable=true"
            - "traefik.http.routers.maildev.rule=Host(`<MAIL_DOMAIN>`)"
            - "traefik.http.routers.maildev.tls=true"
            - "traefik.http.services.maildev.loadbalancer.server.port=1080"
        logging:
            options:
                max-size: "1m"
        healthcheck:
            test: [ "CMD", "wget", "-O", "-", "http://0.0.0.0:1080/healthz" ]

    node:
        image: node:<NODE_VERSION>
        volumes:
            - ./themes/:/var/www/html/themes
            - ./modules/:/var/www/html/modules
        working_dir: /var/www/html
        logging:
            options:
                max-size: "1m"

    cs-fixer:
        build:
            context: ./docker/cs-fixer
            dockerfile: ./Dockerfile
            args:
                PHP_CS_FIXER_VERSION: <PHP_CS_FIXER_VERSION>
        volumes:
            - ./:/var/www/html
        working_dir: /var/www/html
        entrypoint: ['php-cs-fixer']

    blackfire:
        image: blackfire/blackfire
        environment:
            BLACKFIRE_SERVER_ID:
            BLACKFIRE_SERVER_TOKEN:
            BLACKFIRE_CLIENT_ID:
            BLACKFIRE_CLIENT_TOKEN:

    # MJML block — include only if MJML is yes:
    mjml:
        build:
            context: ./docker/mjml
            dockerfile: ./Dockerfile
        user: ${UID:-1000}:${GID:-1000}
        working_dir: /var/www/html
        volumes:
            - ./:/var/www/html
        logging:
            options:
                max-size: "1m"

volumes:
    db: ~
```

Rules:
- Omit the `maildev` service block entirely if MailDev is no.
- Omit the `mjml` service block entirely if MJML is no.
- Keep `blackfire` always.

### 3.2 — `docker-compose.test.yml` (only if Playwright is yes)

```yaml
services:
  playwright:
    build:
      context: .
      dockerfile: docker/playwright/Dockerfile
    ipc: host
    working_dir: /app/tests/playwright
    volumes:
      - ./:/app
      - playwright_node_modules:/app/tests/playwright/node_modules
    ports:
      - "9323:9323"
    environment:
      NODE_PATH: /app/tests/playwright/node_modules
      WEBSITE_TO_TEST_DOMAIN: ~

  traefik:
    networks:
      default:
        aliases:
          - <LOCAL_DOMAIN>

volumes:
  playwright_node_modules:
```

### 3.3 — `Taskfile.yml`

Generate the full `Taskfile.yml` at the project root (for [go-task/task](https://taskfile.dev) — there is no Makefile in this stack, Task is the only build-tool entry point). Follow the naming and structural conventions from the `migrate-makefile-to-taskfile` skill: `version: '3'`, top-level `set:`, colon-namespaced task names, `internal: true` for tasks that only exist as steps of another task, sequential `cmds: [{task: ...}]` (not `deps:`) where ordering matters, and `status:`/`prompt:` used natively instead of transliterating shell idempotency/confirm checks.

Asset tasks are generated once per theme (see themes list). Omit the `test:*` tasks and `COMPOSE_TEST` var if Playwright is no. Omit the `data:*` tasks entirely if the remote SSH target from question 12 is `none`.

```yaml
version: '3'

set: ['errexit', 'nounset', 'pipefail']

vars:
    UID:
        sh: id -u
    # Include only if Playwright is yes:
    COMPOSE_TEST: docker compose -f docker-compose.yml -f docker-compose.test.yml

tasks:
    default:
        desc: List all available tasks.
        cmds:
            - task --list-all --sort alphanumeric

    install:
        desc: Full first-time setup — builds containers, generates certs, updates /etc/hosts, imports the DB dump, builds theme assets, and installs git hooks.
        cmds:
            - task: docker:stop
            - task: docker:build
            - task: mkcert:generate
            - task: docker:start
            - task: db:wait
            - task: hosts:update
            # Omit next line if there are no themes:
            - task: assets:build
            - task: hosts:show
            - task: git:install-hook

    start:
        desc: Start the stack for daily development (no rebuild).
        cmds:
            - task: git:install-hook
            - task: docker:start
            - task: hosts:show

    stop:
        desc: Stop the stack.
        cmds:
            - task: docker:stop

    ###########################################################
    # DOCKER
    ###########################################################
    docker:build:
        desc: Pull upstream images and build local Dockerfiles.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - docker compose pull
            - docker compose build --pull --build-arg HOST_UID={{.UID}}

    docker:start:
        desc: Start the Docker stack in the background.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - docker compose up -d

    docker:stop:
        desc: Stop the Docker stack and remove orphaned containers.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - docker compose down --remove-orphans

    ###########################################################
    # HOSTS
    ###########################################################
    hosts:update:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        status:
            - grep -q '127.0.0.1   <LOCAL_DOMAIN>' /etc/hosts
        cmds:
            - |
                if ! grep -q '127.0.0.1   <LOCAL_DOMAIN>' /etc/hosts; then
                  echo "Updating your /etc/hosts file for <LOCAL_DOMAIN>"
                  echo '127.0.0.1   <LOCAL_DOMAIN>' | sudo tee -a /etc/hosts
                fi
                # Include next block only if MailDev is yes:
                if ! grep -q '127.0.0.1   <MAIL_DOMAIN>' /etc/hosts; then
                  echo "Updating your /etc/hosts file for <MAIL_DOMAIN>"
                  echo '127.0.0.1   <MAIL_DOMAIN>' | sudo tee -a /etc/hosts
                fi
                if ! grep -q '127.0.0.1   <TRAEFIK_DOMAIN>' /etc/hosts; then
                  echo "Updating your /etc/hosts file for <TRAEFIK_DOMAIN>"
                  echo '127.0.0.1   <TRAEFIK_DOMAIN>' | sudo tee -a /etc/hosts
                fi

    hosts:show:
        internal: true
        cmds:
            - |
                echo
                echo "<DISPLAY_NAME> website is available at https://<LOCAL_DOMAIN>/"
                echo "<DISPLAY_NAME> admin is available at https://<LOCAL_DOMAIN>/<ADMIN_FOLDER>/"
                echo
                # Include next line only if MailDev is yes:
                echo "Maildev is available at https://<MAIL_DOMAIN>/"
                echo "Traefik is available at https://<TRAEFIK_DOMAIN>/"

    ###########################################################
    # DATABASE
    ###########################################################
    db:wait:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - until docker compose exec mysql mysql -u<DB_USER> -p<DB_PASSWORD> <DB_NAME> -e 'SELECT 1' > /dev/null 2>&1; do sleep 1; done

    ###########################################################
    # ASSETS
    ###########################################################
    # Generate one assets:build-<theme> task per theme, then assets:build calls them all in sequence.
    # Example for two themes (classic-rocket and madeco):
    assets:build:
        desc: Install npm deps and build production assets for every theme.
        cmds:
            - task: assets:build-<THEME_1_SLUG>
            - task: assets:build-<THEME_2_SLUG>

    assets:build-<THEME_1_SLUG>:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - docker compose run --rm -u {{.UID}}:{{.UID}} node npm ci --prefix="<THEME_1_DEV_PATH>"
            - docker compose run --rm -u {{.UID}}:{{.UID}} node npm run build --prefix="<THEME_1_DEV_PATH>" || true

    # Repeat for each additional theme...

    assets:watch:
        desc: Install npm deps and run the asset watcher for the primary theme.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - docker compose run --rm -u {{.UID}}:{{.UID}} node npm ci --prefix="<PRIMARY_THEME_DEV_PATH>"
            - docker compose run --rm -u {{.UID}}:{{.UID}} node npm run debug --prefix="<PRIMARY_THEME_DEV_PATH>" || true

    ###########################################################
    # SSL
    ###########################################################
    mkcert:install:
        internal: true
        status:
            - command -v mkcert
        cmds:
            - |
                echo 'mkcert is not installed on this system'
                if [ "$(uname -s | tr A-Z a-z)" = 'darwin' ]; then
                  echo "Installing mkcert and nss via brew"
                  brew install mkcert
                  brew install nss
                else
                  echo "Downloading and installing libnss3-tools and mkcert binary."
                  sudo apt install libnss3-tools
                  sudo curl -L 'https://github.com/FiloSottile/mkcert/releases/download/v1.4.3/mkcert-v1.4.3-linux-amd64' -o /usr/local/bin/mkcert
                  sudo chmod +x /usr/local/bin/mkcert
                fi
            - mkcert -install

    mkcert:generate:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - task: mkcert:install
            - mkcert -cert-file ./docker/traefik/certs/local-cert.pem -key-file ./docker/traefik/certs/local-key.pem "<LOCAL_DOMAIN>" "<MAIL_DOMAIN>" "<TRAEFIK_DOMAIN>"

    ###########################################################
    # DATA — omit this whole section if the remote SSH target is 'none'
    ###########################################################
    data:synchronize:
        desc: Pull a fresh DB dump from <REMOTE_SSH_HOST>, reload it locally, and anonymize customer emails/addresses.
        prompt: This will overwrite your local database with a fresh copy from <REMOTE_SSH_HOST>. Continue?
        cmds:
            - task: data:dump-remote
            # Omit next line if the remote images path is 'none':
            - task: data:sync-images
            - task: data:reload-local
            - task: data:anonymize

    data:dump-remote:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - ssh <REMOTE_SSH_HOST> '<REMOTE_DUMP_CMD>' > ./docker/mysql/dump.sql

    # Omit this task if the remote images path is 'none':
    data:sync-images:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - rsync -az --progress <REMOTE_SSH_HOST>:<REMOTE_IMG_PATH>/ ./img/

    data:reload-local:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - docker compose exec -T mysql mysql -uroot -proot -e "DROP DATABASE IF EXISTS <DB_NAME>; CREATE DATABASE <DB_NAME>;"
            - docker compose exec -T mysql mysql -u<DB_USER> -p<DB_PASSWORD> <DB_NAME> < ./docker/mysql/dump.sql

    data:anonymize:
        internal: true
        desc: Scrub customer emails and addresses in the local DB.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - |
                docker compose exec -T mysql mysql -u<DB_USER> -p<DB_PASSWORD> <DB_NAME> <<'SQL'
                UPDATE <DB_PREFIX>customer SET
                  email = CONCAT('customer', id_customer, '@example.test'),
                  firstname = CONCAT('Firstname', id_customer),
                  lastname = CONCAT('Lastname', id_customer),
                  birthday = NULL;
                UPDATE <DB_PREFIX>address SET
                  address1 = CONCAT(id_address, ' Anonymized Street'),
                  address2 = '',
                  phone = '0000000000',
                  phone_mobile = '0000000000',
                  vat_number = '';
                SQL

    ###########################################################
    # MISC.
    ###########################################################
    misc:permissions:
        desc: Fix file ownership after running containers as root.
        cmds:
            - sudo chown -R $USER:$USER .

    ###########################################################
    # TESTING — include this whole section only if Playwright is yes
    ###########################################################
    test:start:
        desc: Start the Playwright test stack.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - '{{.COMPOSE_TEST}} up -d'

    test:stop:
        desc: Stop the Playwright test stack.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - '{{.COMPOSE_TEST}} down --remove-orphans'

    test:dashboard:
        desc: Open the interactive Playwright UI.
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - WEBSITE_TO_TEST_DOMAIN=<LOCAL_DOMAIN> {{.COMPOSE_TEST}} run --rm --service-ports --use-aliases playwright /bin/bash -c "npx playwright test --ui --ui-host 0.0.0.0 --ui-port 9323"

    ###########################################################
    # GIT HOOKS
    ###########################################################
    git:install-hook:
        internal: true
        dir: '{{.TASKFILE_DIR}}'
        cmds:
            - rm -f .git/hooks/prepare-commit-msg
            - cp ./scripts/git/pre-commit.hook ./.git/hooks/pre-commit
            - mkdir -p ./.git/hooks/pre-commit-scripts/
            - cp ./scripts/git/pre-commit/* ./.git/hooks/pre-commit-scripts/
            - chmod +x ./.git/hooks/pre-commit ./.git/hooks/pre-commit-scripts/*.sh
```

Rules for Taskfile.yml:
- If there are no themes, omit the entire `ASSETS` section (`assets:build`, per-theme sub-tasks, `assets:watch`) and remove `assets:build` from `install`'s `cmds`.
- If only one theme, `assets:build` calls only one sub-task.
- The `primary theme` for `assets:watch` is the last theme in the list (the custom one), or the only one if there is just one.
- Omit MailDev lines in `hosts:update` and `hosts:show` if MailDev is no.
- Omit the entire `TESTING` section and `COMPOSE_TEST` var if Playwright is no.
- Omit the entire `DATA` section if the remote SSH target (question 12) is `none`; omit only `data:sync-images` (and its reference in `data:synchronize`) if just the images path is `none`.
- Task names use two-space indentation and `-` for list items — standard YAML, not tabs.

### 3.4 — `docker/traefik/traefik.yml`

```yaml
global:
  sendAnonymousUsage: false

api:
  dashboard: true
  insecure: true

providers:
  docker:
    endpoint: "unix:///var/run/docker.sock"
    watch: true
    exposedByDefault: false

  file:
    filename: /etc/traefik/config.yml
    watch: true

log:
  level: INFO
  format: common

entryPoints:
  http:
    address: ":80"
    http:
      redirections:
        entryPoint:
          to: https
          scheme: https
  https:
    address: ":443"
```

This file is identical across all projects — no substitutions needed.

### 3.5 — `docker/traefik/config.yml`

```yaml
http:
  routers:
    traefik:
      rule: "Host(`<TRAEFIK_DOMAIN>`)"
      service: "api@internal"
      tls: {}
tls:
  certificates:
    - certFile: "/etc/certs/local-cert.pem"
      keyFile: "/etc/certs/local-key.pem"
```

### 3.6 — `docker/traefik/certs/.gitkeep`

Empty file. The `certs/` directory must exist for Traefik to mount it; mkcert will populate it at `task install` time.

### 3.7 — `docker/mysql/app.cnf`

```ini
[mysqld]
innodb_flush_log_at_trx_commit=0
sql_mode=NO_ENGINE_SUBSTITUTION
```

This file is identical across all projects.

### 3.8 — `docker/mysql/init.sh`

```bash
#!/bin/bash

ls -l /dump
echo '*************** Start init of databases ***************'

echo 'Creating databases...'
mysql -u root -p$MYSQL_ROOT_PASSWORD -e "CREATE DATABASE IF NOT EXISTS $<SLUG_UPPER>_DB_DATABASE;"
echo 'Databases created'

echo 'Creating users...'
mysql -u root -p$MYSQL_ROOT_PASSWORD -e "CREATE USER '$<SLUG_UPPER>_DB_USER'@'%' IDENTIFIED BY '$<SLUG_UPPER>_DB_PASSWORD';"
echo 'Users created'

echo 'Granting privileges...'
mysql -u root -p$MYSQL_ROOT_PASSWORD -e "GRANT ALL PRIVILEGES ON $<SLUG_UPPER>_DB_DATABASE.* TO '$<SLUG_UPPER>_DB_USER'@'%';"
echo 'Privileges granted'

echo 'Installing <DISPLAY_NAME> database...'
mysql -u $<SLUG_UPPER>_DB_USER -p$<SLUG_UPPER>_DB_PASSWORD $<SLUG_UPPER>_DB_DATABASE < /dump/dump.sql
mysql -u $<SLUG_UPPER>_DB_USER -p$<SLUG_UPPER>_DB_PASSWORD $<SLUG_UPPER>_DB_DATABASE -e "UPDATE <DB_PREFIX>configuration SET value = '<LOCAL_DOMAIN>' WHERE name IN ('PS_SHOP_DOMAIN', 'PS_SHOP_DOMAIN_SSL');"
mysql -u $<SLUG_UPPER>_DB_USER -p$<SLUG_UPPER>_DB_PASSWORD $<SLUG_UPPER>_DB_DATABASE -e "UPDATE <DB_PREFIX>configuration SET value = '<DISPLAY_NAME>' WHERE name IN ('PS_SHOP_NAME');"
mysql -u $<SLUG_UPPER>_DB_USER -p$<SLUG_UPPER>_DB_PASSWORD $<SLUG_UPPER>_DB_DATABASE -e "UPDATE <DB_PREFIX>shop_url SET domain = '<LOCAL_DOMAIN>', domain_ssl = '<LOCAL_DOMAIN>';"
mysql -u $<SLUG_UPPER>_DB_USER -p$<SLUG_UPPER>_DB_PASSWORD $<SLUG_UPPER>_DB_DATABASE -e "UPDATE <DB_PREFIX>employee SET passwd = MD5('diy6JFGIejCCmdfnX0vCv1KEOAOyNYQQSM8p65iQFjuvxIh6XXPcVUuIpassword') where 1;"
echo '<DISPLAY_NAME> database installed'

echo '*************** End of databases init ***************'
```

### 3.9 — `docker/mysql/dump.sql`

Create an empty placeholder file. Tell the user they must replace it with the actual database dump before running `task install`.

### 3.10 — `docker/nginx/Dockerfile`

```dockerfile
FROM nginx:1.10.3

COPY *.conf /etc/nginx/conf.d/

RUN mkdir -p /etc/nginx/conf.d/redirects
COPY redirect/*.redirects /etc/nginx/conf.d/redirects/
```

Also create `docker/nginx/redirect/.gitkeep` — an empty placeholder for the redirects directory.

### 3.11 — `docker/nginx/<SLUG>.conf`

Use `<SLUG>.conf` as the filename (e.g. `madeco.conf`).

```nginx
map $request_uri $is_retired_url {
  include ./conf.d/redirects/410.redirects;
}

server {
    resolver 127.0.0.11;

    listen 80;

    server_name <LOCAL_DOMAIN>;

    root /var/www/html;

    index index.php;

    error_page 404 /index.php?controller=404;
    error_page 410 /index.php?controller=pagedeleted;

    gzip on;
    gzip_vary on;
    gzip_proxied any;

    client_max_body_size 128M;

    gzip_types
        application/atom+xml
        application/javascript
        application/json
        application/ld+json
        application/manifest+json
        application/rss+xml
        application/vnd.geo+json
        application/vnd.ms-fontobject
        application/x-font-ttf
        application/x-web-app-manifest+json
        application/xhtml+xml
        application/xml
        font/opentype
        image/bmp
        image/svg+xml
        image/x-icon
        text/cache-manifest
        text/css
        text/plain
        text/vcard
        text/vnd.rim.location.xloc
        text/vtt
        text/x-component
        text/x-cross-domain-policy;

    gzip_disable "MSIE [1-6]\.(?!.*SV1)";

    location ~* \.(eot|otf|ttf|woff(?:2)?)$ {
        add_header Access-Control-Allow-Origin *;
    }

    location = /favicon.ico {
        auth_basic off;
        allow all;
        log_not_found off;
        access_log off;
    }

    location = /robots.txt {
        auth_basic off;
        allow all;
        log_not_found off;
        access_log off;
    }

    location / {
        if ($is_retired_url) {
          return 410;
        }

        rewrite ^/([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$1$2$3.jpg;
        rewrite ^/([0-9])([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$2/$1$2$3$4.jpg;
        rewrite ^/([0-9])([0-9])([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$2/$3/$1$2$3$4$5.jpg;
        rewrite ^/([0-9])([0-9])([0-9])([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$2/$3/$4/$1$2$3$4$5$6.jpg;
        rewrite ^/([0-9])([0-9])([0-9])([0-9])([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$2/$3/$4/$5/$1$2$3$4$5$6$7.jpg;
        rewrite ^/([0-9])([0-9])([0-9])([0-9])([0-9])([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$2/$3/$4/$5/$6/$1$2$3$4$5$6$7$8.jpg;
        rewrite ^/([0-9])([0-9])([0-9])([0-9])([0-9])([0-9])([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$2/$3/$4/$5/$6/$7/$1$2$3$4$5$6$7$8$9.jpg;
        rewrite ^/([0-9])([0-9])([0-9])([0-9])([0-9])([0-9])([0-9])([0-9])(-[_a-zA-Z0-9-]*)?(-[0-9]+)?/.+.jpg$ /img/p/$1/$2/$3/$4/$5/$6/$7/$8/$1$2$3$4$5$6$7$8$9$10.jpg;
        rewrite ^/c/([0-9]+)(-[.*_a-zA-Z0-9-]*)(-[0-9]+)?/.+.jpg$ /img/c/$1$2$3.jpg;
        rewrite ^/c/([a-zA-Z_-]+)(-[0-9]+)?/.+.jpg$ /img/c/$1$2.jpg;

        rewrite ^images_ie/?([^/]+)\.(jpe?g|png|gif)$ js/jquery/plugins/fancybox/images/$1.$2 last;

        rewrite ^/api/?(.*)$ /webservice/dispatcher.php?url=$1 last;

        rewrite ^(/install(?:-dev)?/sandbox)/(.*) /$1/test.php last;

        try_files $uri $uri/ /index.php?$args;
    }

    location /<ADMIN_FOLDER>/ {
        if (!-e $request_filename) {
            rewrite ^/.*$ /<ADMIN_FOLDER>/index.php last;
        }
    }

    location ~ /\. {
        deny all;
    }
    location ~ ^/(app|bin|cache|classes|config|controllers|docs|localization|override|src|tests|tools|translations|travis-scripts|vendor|var)/ {
        deny all;
    }
    location ~ ^/modules/.*/vendor/ {
        deny all;
    }
    location ~ \.(yml|log|tpl|twig|sass)$ {
        deny all;
    }

    location /upload {
        location ~ \.php$ {
            deny all;
        }
    }

    # Image fallback block — include only if image fallback proxy is set:
    location ~ \.jpg$ {
        location ~ \.php$ {
            deny all;
        }
        try_files $uri @image_fallback;
    }

    location @image_fallback {
        set $upstream_url <IMAGE_FALLBACK_PROXY>;
        proxy_pass http://$upstream_url$uri;
        proxy_set_header "Host" $upstream_url;
        proxy_ssl_verify off;
    }
    # End image fallback block

    location ~ \.php$ {
        try_files $fastcgi_script_name /index.php$uri&$args =404;

        fastcgi_index  index.php;

        fastcgi_split_path_info ^(.+\.php)(/.+)$;

        include       fastcgi_params;

        fastcgi_param PATH_INFO       $fastcgi_path_info;
        fastcgi_param PATH_TRANSLATED $document_root$fastcgi_path_info;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;

        set $upstream php-fpm:9000;
        fastcgi_pass $upstream;

        fastcgi_keep_conn on;
        fastcgi_read_timeout 300s;
        fastcgi_send_timeout 30s;

        fastcgi_buffer_size 256k;
        fastcgi_buffers 256 16k;
        fastcgi_busy_buffers_size 256k;
    }
}
```

Rules for the nginx config:
- If image fallback proxy is `none`, omit both the `location ~ \.jpg$` block and the `location @image_fallback` block entirely.
- Replace `<IMAGE_FALLBACK_PROXY>` with the value provided.

### 3.12 — `docker/php-fpm/Dockerfile`

```dockerfile
FROM php:<PHP_VERSION>-fpm

ARG HOST_UID=1000

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        jpegoptim \
        imagemagick \
        libfreetype6-dev \
        libicu-dev \
        libjpeg-dev \
        libmagickwand-dev \
        libpng-dev \
        libzip-dev \
        locales \
        net-tools \
        iputils-ping \
        netcat-traditional \
        dnsutils \
    && docker-php-ext-configure zip \
    && docker-php-ext-configure gd --with-freetype=/usr/include/ --with-jpeg=/usr/include/ \
    && docker-php-ext-install -j$(nproc) \
        bcmath \
        gd \
        intl \
        mysqli \
        opcache \
        pdo_mysql \
        zip \
        soap \
    && pecl install \
        imagick \
        excimer \
    && docker-php-ext-enable imagick \
    && docker-php-ext-enable excimer \
    && rm -rf /var/lib/apt/lists/*

RUN sed -i '/fr_FR.UTF-8/s/^# //g' /etc/locale.gen \
    && locale-gen

ENV LANG 'fr_FR.UTF-8'
ENV LC_ALL 'fr_FR.UTF-8'

RUN if [ ${HOST_UID:-0} -ne 0 ]; then \
    deluser www-data \
        && addgroup --gid ${HOST_UID} www-data \
        && adduser --uid ${HOST_UID} --gid ${HOST_UID} --home /var/www --gecos 'www-data' --disabled-password --shell /usr/sbin/nologin www-data \
        && adduser www-data www-data \
        && chown -R www-data:www-data /var/www; \
fi

RUN ln -s $PHP_INI_DIR/php.ini-production $PHP_INI_DIR/php.ini
COPY app.ini $PHP_INI_DIR/conf.d/app.ini

RUN mkdir -p /var/www/html/var/cache \
    && chown -R www-data:www-data /var/www/html/var/cache

RUN version=$(php -r "echo PHP_MAJOR_VERSION.PHP_MINOR_VERSION;") \
    && architecture=$(uname -m) \
    && curl -A "Docker" -o /tmp/blackfire-probe.tar.gz -sL "https://blackfire.io/api/v1/releases/probe/php/linux/${architecture}/${version}" \
    && mkdir -p /tmp/blackfire \
    && tar -xzf /tmp/blackfire-probe.tar.gz -C /tmp/blackfire \
    && mv /tmp/blackfire/blackfire-*.so "$(php -r 'echo ini_get("extension_dir");')/blackfire.so" \
    && echo "extension=blackfire.so" > /usr/local/etc/php/conf.d/blackfire.ini \
    && echo "blackfire.agent_socket=tcp://blackfire:8307" >> /usr/local/etc/php/conf.d/blackfire.ini \
    && rm -rf /tmp/blackfire /tmp/blackfire-probe.tar.gz
USER www-data
```

### 3.13 — `docker/php-fpm/app.ini`

```ini
max_input_vars = 50000
memory_limit = 512M
post_max_size = 128M
upload_max_filesize = 128M
max_execution_time = 300s
```

### 3.14 — `docker/php-cli/Dockerfile`

```dockerfile
FROM php:<PHP_VERSION>-cli

ARG HOST_UID=1000

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        libfreetype6-dev \
        libicu-dev \
        libjpeg-dev \
        libmagickwand-dev \
        libpng-dev \
        libzip-dev \
        locales \
    && docker-php-ext-configure zip \
    && docker-php-ext-configure gd --with-freetype=/usr/include/ --with-jpeg=/usr/include/ \
    && docker-php-ext-install -j$(nproc) \
        bcmath \
        gd \
        intl \
        mysqli \
        opcache \
        pdo_mysql \
        zip \
        soap \
    && pecl install imagick \
    && docker-php-ext-enable imagick \
    && rm -rf /var/lib/apt/lists/*

RUN sed -i '/fr_FR.UTF-8/s/^# //g' /etc/locale.gen \
    && locale-gen

ENV LANG 'fr_FR.UTF-8'
ENV LC_ALL 'fr_FR.UTF-8'

RUN if [ ${HOST_UID:-0} -ne 0 ]; then \
    deluser www-data \
        && addgroup --gid ${HOST_UID} www-data \
        && adduser --uid ${HOST_UID} --gid ${HOST_UID} --home /var/www --gecos 'www-data' --disabled-password --shell /usr/sbin/nologin www-data \
        && adduser www-data www-data \
        && chown -R www-data:www-data /var/www; \
fi

RUN ln -s $PHP_INI_DIR/php.ini-production $PHP_INI_DIR/php.ini
COPY app.ini $PHP_INI_DIR/conf.d/app.ini

COPY --from=composer:latest /usr/bin/composer /usr/bin/composer

RUN mkdir -p /var/www/html/var/cache \
    && chown -R www-data:www-data /var/www/html/var/cache

USER www-data
```

### 3.15 — `docker/php-cli/app.ini`

```ini
max_input_vars = 50000
memory_limit = 256M
post_max_size = 128M
upload_max_filesize = 128M
```

### 3.16 — `docker/cs-fixer/Dockerfile`

```dockerfile
FROM php:7.2.24-cli

ARG PHP_CS_FIXER_VERSION

RUN curl -o 'php-cs-fixer' -L "https://github.com/FriendsOfPHP/PHP-CS-Fixer/releases/download/v${PHP_CS_FIXER_VERSION:=<PHP_CS_FIXER_VERSION>}/php-cs-fixer.phar"
RUN chmod +x php-cs-fixer
RUN mv php-cs-fixer /usr/bin
```

### 3.17 — `docker/mjml/Dockerfile` (only if MJML is yes)

```dockerfile
FROM node:20-alpine

RUN npm i -g mjml@<MJML_VERSION>

WORKDIR /var/www/html

ENTRYPOINT ["mjml"]
```

### 3.18 — `docker/playwright/Dockerfile` (only if Playwright is yes)

```dockerfile
FROM mcr.microsoft.com/playwright:focal
WORKDIR /app/tests/playwright
COPY tests/playwright/package*.json ./
RUN npm ci && npx playwright install --with-deps chromium
```

Also create these empty placeholder files:
- `tests/playwright/tests/.gitkeep`
- `tests/playwright/utils/.gitkeep`

And `tests/playwright/package.json`:

```json
{
  "name": "tests",
  "version": "1.0.0",
  "description": "",
  "main": "index.js",
  "scripts": {},
  "keywords": [],
  "author": "",
  "license": "ISC",
  "devDependencies": {
    "@playwright/test": "^1.45.2"
  }
}
```

### 3.19 — `docker/crontab-checker/Dockerfile`

```dockerfile
FROM debian:9.13

RUN apt-get update && apt-get install --no-install-recommends -y cron
```

---

## Step 4 — Post-setup checklist

After all files are written, tell the user:

1. **Task required** — this project uses [Task](https://taskfile.dev) (`go-task`), not Make. Tell the user to install it (`brew install go-task`, or see the Task install docs) if `task --version` fails.
2. **dump.sql required** — Place the database dump at `docker/mysql/dump.sql` before running `task install`. The file was created as an empty placeholder.
3. **SSL certificates** — `task install` runs `mkcert:generate` automatically. If `mkcert` is not installed, the Taskfile will install it. The certs land in `docker/traefik/certs/` which is gitignored by default — add it to `.gitignore` if not already there.
4. **Git hooks** — `git:install-hook` expects hook scripts at `scripts/git/pre-commit.hook` and `scripts/git/pre-commit/`. Copy them from another project or create them. The hooks used in the reference project run: `php-cs.sh`, `npm-check.sh`, `prettier.sh`, `php-cs-fixer.sh`, `mjml-check.sh`.
5. **Nginx redirect rules** — The nginx config includes redirects from `docker/nginx/redirect/`. If you need 410 redirect rules, create `.redirects` files in that directory. The placeholder `docker/nginx/redirect/.gitkeep` was created.
6. **MailDev** (if included) — accessible at `https://<MAIL_DOMAIN>/` after `task install`.
7. **MJML** (if included) — run email template compilation with `docker compose run --rm mjml <args>`.
8. **Playwright** (if included) — run `task test:start` to build the test stack, then `task test:dashboard` for the interactive UI at `http://localhost:9323`. Write test specs under `tests/playwright/tests/`.
9. **Blackfire** — set `BLACKFIRE_SERVER_ID`, `BLACKFIRE_SERVER_TOKEN`, `BLACKFIRE_CLIENT_ID`, `BLACKFIRE_CLIENT_TOKEN` in a `.env` file at the project root (not committed) to enable profiling.
10. **Data sync** (if included) — `task data:synchronize` requires working SSH access to `<REMOTE_SSH_HOST>` and overwrites the local DB. It only anonymizes the `customer` and `address` tables (email, name, phone, address lines) — extend `data:anonymize` in the Taskfile if other tables hold PII in this project.
11. **First run** — execute `task install` to pull images, build containers, generate SSL certs, update `/etc/hosts`, import the DB dump, and build theme assets. Run `task` (or `task --list-all`) on its own to see every available task.
12. Print a summary table of all generated files and their purpose.
