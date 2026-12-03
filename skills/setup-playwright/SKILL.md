# Skill: setup-playwright

Set up Playwright end-to-end test infrastructure in a PrestaShop project running on Docker Compose.

## Trigger

User types `/setup-playwright` or asks to add/setup Playwright or e2e tests to the project.

## Step 1 — Gather information

Ask the user for:

1. **Local domain(s)** — the project's local domain name(s) used as Traefik network aliases (e.g. `www.myproject.local`). Multiple domains are comma- or space-separated.

Do not proceed until you have the answer.

## Step 2 — Create files

Run all Write tool calls in parallel.

### 2.1 — `docker/playwright/Dockerfile`

```dockerfile
FROM mcr.microsoft.com/playwright:focal
WORKDIR /app/tests/playwright
COPY tests/playwright/package*.json ./
RUN npm install && npx playwright install --with-deps chromium
```

### 2.2 — `docker-compose.test.yml`

Template the aliases list with one entry per domain provided by the user.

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
      - /app/tests/playwright/node_modules
    ports:
      - "9323:9323"
    environment:
      NODE_PATH: /app/tests/playwright/node_modules
      WEBSITE_TO_TEST_DOMAIN: ${WEBSITE_TO_TEST_DOMAIN:-}

  traefik:
    networks:
      default:
        aliases:
          - <DOMAIN_1>
          # - <DOMAIN_2>
```

### 2.3 — `tests/playwright/package.json`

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

### 2.4 — `tests/playwright/playwright.config.js`

```js
// @ts-check
const {devices} = require('@playwright/test');

const config = {
    testDir: './tests',
    timeout: 30 * 1000,
    expect: {
        timeout: 5000
    },
    forbidOnly: !!process.env.CI,
    retries: process.env.CI ? 1 : 0,
    workers: process.env.CI ? 1 : undefined,
    fullyParallel: true,
    reporter: [
        ['html', {open: process.env.CI ? 'never' : 'on-failure'}],
        ['blob'],
    ],
    use: {
        actionTimeout: 0,
        trace: !!process.env.CI ? 'on' : 'retain-on-failure',
        video: process.env.CI ? 'on' : 'retain-on-failure',
        screenshot: process.env.CI ? 'on' : 'only-on-failure',
        ignoreHTTPSErrors: true,
    },
    projects: [
        {
            name: 'chromium',
            use: {
                ...devices['Desktop Chrome'],
            },
        },
        // { name: 'firefox', use: { ...devices['Desktop Firefox'] } },
        // { name: 'webkit', use: { ...devices['Desktop Safari'] } },
        // { name: 'Mobile Chrome', use: { ...devices['Pixel 5'] } },
        // { name: 'Mobile Safari', use: { ...devices['iPhone 12'] } },
    ],
    outputDir: 'test-results/',
};

if (process.env.CI) {
    config.reporter.push(['junit', {outputFile: 'tests-results.junit.xml'}]);
    config.projects.push({
        name: 'webkit',
        use: {
            ...devices['Desktop Safari'],
        },
    });
}

if (process.env.TESTS_HTTP_AUTH_USER && process.env.TESTS_HTTP_AUTH_PASSWORD) {
    config.use.httpCredentials = {
        username: process.env.TESTS_HTTP_AUTH_USER,
        password: process.env.TESTS_HTTP_AUTH_PASSWORD
    };
}

module.exports = config;
```

### 2.5 — `tests/playwright/tests/.gitkeep`

Empty file.

### 2.6 — `tests/playwright/utils/.gitkeep`

Empty file.

## Step 3 — Patch `Makefile`

### 3.1 — Add `COMPOSE_TEST` variable

Find the line `COMPOSE=docker compose` and add the `COMPOSE_TEST` variable immediately after it:

```makefile
COMPOSE=docker compose
COMPOSE_TEST=docker compose -f docker-compose.yml -f docker-compose.test.yml
```

### 3.2 — Add testing targets

Find the `###########################################################` block that precedes the `# APP` section and insert a new `TESTING` section before it:

```makefile
###########################################################
# TESTING
###########################################################
.PHONY: start-test
start-test:
	$(COMPOSE_TEST) up -d

.PHONY: stop-test
stop-test:
	$(COMPOSE_TEST) down --remove-orphans

.PHONY: playwright-dashboard
playwright-dashboard:
	$(COMPOSE_TEST) run --rm --service-ports --use-aliases playwright /bin/bash -c "npx playwright test --ui --ui-host 0.0.0.0 --ui-port 9323"

```

Use the Edit tool. The indentation inside Makefile targets must be a **tab character**, not spaces.

## Step 4 — Update `.gitignore`

Check whether `.gitignore` exists at the project root. If it does, append the following block (only if those entries are not already present):

```
# Playwright
tests/playwright/playwright-report/
tests/playwright/blob-report/
tests/playwright/test-results/
```

## Step 5 — Post-setup instructions

Tell the user:

1. Add `WEBSITE_TO_TEST_DOMAIN=<their-domain>` to the project's `.env` file so the Playwright container knows which host to test against.
2. If HTTP basic auth is needed, also add `TESTS_HTTP_AUTH_USER=` and `TESTS_HTTP_AUTH_PASSWORD=` to `.env`.
3. Run `make start-test` to build the Docker image and start the test stack (first build will take a few minutes).
4. Run `make playwright-dashboard` to open the Playwright interactive UI at `http://localhost:9323`.
5. Write test specs under `tests/playwright/tests/` (`.spec.js` or `.spec.ts`).
6. Put shared helpers and page objects under `tests/playwright/utils/`.
7. In tests, use `process.env.WEBSITE_TO_TEST_DOMAIN` to build URLs:
   ```js
   const baseUrl = `https://${process.env.WEBSITE_TO_TEST_DOMAIN}`;
   await page.goto(`${baseUrl}/my-page`);
   ```
