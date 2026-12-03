# Skill: new-prestashop-module

Create a new PrestaShop 8.x module following the Agencetourix conventions used in this project.

## Trigger

User types `/new-prestashop-module` or asks to scaffold / create a new PrestaShop module.

## Step 1 — Gather information

Before generating anything, ask the user for:

1. **Module name** — lowercase alphanumeric, prefixed with `invx` (e.g. `invxpayment`)
2. **Display name** — human-readable (e.g. `Invx - Payment Gateway`)
3. **Description** — one sentence describing what the module does
4. **Tab** — PrestaShop back-office tab. Options:
   - `administration`
   - `front_office_features`
   - `other` (default)
   - `billing_invoicing`, `checkout`, `content_management`, `dashboard`, `emailing`, `merchandizing`, `payment`, `pricing_promotion`, `search_filter`, `seo`, `shipping_logistics`, `smart_shopping`, `social_networks`
5. **Has admin configuration page?** (yes / no) — determines if `getContent()` and a form class are needed
6. **Has front-end templates?** (yes / no) — determines if `views/templates/` is needed
7. **Has Symfony console command?** (yes / no) — determines if `src/Command/` and `config/services.yml` are needed
8. **Hooks to register** — list of PrestaShop hook names (can be empty)

Do not proceed until you have all answers.

## Step 2 — Derive values

From the module name `invxfoo`, derive:

- `$className` = `invxfoo` (lowercase, same as name — PrestaShop convention)
- `$namespace` = `PrestaShop\Module\InvxFoo` (PascalCase of the module name, e.g. `invxfoo` → `InvxFoo`)
- `$composerName` = `agencetourix/invxfoo`
- `$moduleDir` = `modules/invxfoo/` (relative to project root)
- `$srcNamespace` = `PrestaShop\\Module\\InvxFoo\\`

## Step 3 — Generate files

Create the following files inside `modules/<modulename>/`. All files must be created with the Write tool.

### 3.1 — `index.php` (always)

Exact copy — never modify this file:

```php
<?php
/**
 * 2007-2020 PrestaShop SA and Contributors
 *
 * NOTICE OF LICENSE
 *
 * This source file is subject to the Academic Free License 3.0 (AFL-3.0)
 * that is bundled with this package in the file LICENSE.txt.
 * It is also available through the world-wide-web at this URL:
 * https://opensource.org/licenses/AFL-3.0
 * If you did not receive a copy of the license and are unable to
 * obtain it through the world-wide-web, please send an email
 * to license@prestashop.com so we can send you a copy immediately.
 *
 * DISCLAIMER
 *
 * Do not edit or add to this file if you wish to upgrade PrestaShop to newer
 * versions in the future. If you wish to customize PrestaShop for your
 * needs please refer to http://www.prestashop.com for more information.
 *
 * @author    PrestaShop SA <contact@prestashop.com>
 * @copyright 2007-2020 PrestaShop SA and Contributors
 * @license   https://opensource.org/licenses/AFL-3.0 Academic Free License 3.0 (AFL-3.0)
 * International Registered Trademark & Property of PrestaShop SA
 */

header("Expires: Mon, 26 Jul 1997 05:00:00 GMT");
header("Last-Modified: ".gmdate("D, d M Y H:i:s")." GMT");

header("Cache-Control: no-store, no-cache, must-revalidate");
header("Cache-Control: post-check=0, pre-check=0", false);
header("Pragma: no-cache");

header("Location: ../");
exit;
```

### 3.2 — `config_fr.xml` (always)

```xml
<?xml version="1.0" encoding="UTF-8" ?>
<module>
    <name><MODULE_NAME></name>
    <displayName><![CDATA[<DISPLAY_NAME>]]></displayName>
    <version><![CDATA[1.0.0]]></version>
    <description><![CDATA[<DESCRIPTION>]]></description>
    <author><![CDATA[Agencetourix]]></author>
    <tab><![CDATA[<TAB>]]></tab>
    <confirmUninstall><![CDATA[Are you sure you want to uninstall?]]></confirmUninstall>
    <is_configurable><1 if has config page, else 0></is_configurable>
    <need_instance>0</need_instance>
</module>
```

### 3.3 — `composer.json` (always)

```json
{
    "name": "agencetourix/<MODULE_NAME>",
    "require": {
        "php": ">=8.1.0"
    },
    "autoload": {
        "psr-4": {
            "PrestaShop\\Module\\<PascalCaseName>\\": "src/"
        }
    },
    "config": {
        "preferred-install": "dist",
        "prepend-autoloader": false
    },
    "type": "prestashop-module"
}
```

### 3.4 — Main module file `<modulename>.php` (always)

Follow this exact structure. Adapt the constructor properties, install/uninstall, and hook methods to what was requested.

```php
<?php

declare(strict_types=1);

if (!defined('_PS_VERSION_')) {
    exit;
}

class <ClassName> extends Module
{
    public function __construct()
    {
        $this->name = '<modulename>';
        $this->tab = '<tab>';
        $this->version = '1.0.0';
        $this->author = 'Agencetourix';
        $this->need_instance = 0;
        $this->ps_versions_compliancy = ['min' => '8.0', 'max' => _PS_VERSION_];
        $this->bootstrap = true;

        parent::__construct();

        $this->displayName = $this->l('<Display Name>');
        $this->description = $this->l('<Description>');
        $this->confirmUninstall = $this->l('Are you sure you want to uninstall?');
    }

    public function install(): bool
    {
        return parent::install()
            /* && $this->registerHook('hookName') */ ;
    }

    public function uninstall(): bool
    {
        return parent::uninstall()
            /* && $this->unregisterHook('hookName') */ ;
    }

    /* --- If has config page --- */
    public function getContent(): string
    {
        return (new \PrestaShop\Module\<PascalCaseName>\Form\Configuration($this))->renderForm();
    }
    /* --- End config page --- */

    /* --- One method per registered hook --- */
    // public function hook<HookName>(array $params): string { return ''; }

    public function isUsingNewTranslationSystem(): bool
    {
        return true;
    }
}
```

Rules:
- Always add `declare(strict_types=1);`
- Always add the `if (!defined('_PS_VERSION_')) { exit; }` guard
- Class name is the **exact same string as the module name** (PrestaShop requires this)
- Use `['min' => '8.0', 'max' => _PS_VERSION_]` for PS 8.x targeting
- Add real hook registrations in install/uninstall when hooks were requested (remove the comment placeholders)

### 3.5 — `src/Form/Configuration.php` (only if has admin config page)

```php
<?php

declare(strict_types=1);

namespace PrestaShop\Module\<PascalCaseName>\Form;

use HelperForm;
use Module;
use Tools;

class Configuration
{
    // Define your config keys as constants
    // const MY_MODULE_SETTING = 'MY_MODULE_SETTING';

    private Module $module;

    public function __construct(Module $module)
    {
        $this->module = $module;
    }

    public function renderForm(): string
    {
        $output = '';

        if (Tools::isSubmit('submit' . $this->module->name)) {
            // Configuration::updateValue(self::MY_MODULE_SETTING, Tools::getValue('my_setting'));
            $output .= $this->module->displayConfirmation($this->module->l('Settings saved.'));
        }

        return $output . $this->displayForm();
    }

    private function displayForm(): string
    {
        $helper = new HelperForm();
        $helper->module = $this->module;
        $helper->name_controller = $this->module->name;
        $helper->token = \Tools::getAdminTokenLite('AdminModules');
        $helper->currentIndex = \AdminController::$currentIndex . '&configure=' . $this->module->name;
        $helper->submit_action = 'submit' . $this->module->name;
        $helper->default_form_language = (int) \Configuration::get('PS_LANG_DEFAULT');

        $fields_form = [
            'form' => [
                'legend' => [
                    'title' => $this->module->l('Settings'),
                    'icon' => 'icon-cogs',
                ],
                'input' => [
                    // Add your form fields here
                    // [
                    //     'type' => 'text',
                    //     'label' => $this->module->l('My Setting'),
                    //     'name' => 'my_setting',
                    //     'required' => true,
                    // ],
                ],
                'submit' => [
                    'title' => $this->module->l('Save'),
                ],
            ],
        ];

        // $helper->fields_value['my_setting'] = Configuration::get(self::MY_MODULE_SETTING, '');

        return $helper->generateForm([$fields_form]);
    }
}
```

### 3.6 — `src/Command/<CommandName>Command.php` (only if has Symfony console command)

```php
<?php

declare(strict_types=1);

namespace PrestaShop\Module\<PascalCaseName>\Command;

use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Input\InputInterface;
use Symfony\Component\Console\Input\InputArgument;
use Symfony\Component\Console\Output\OutputInterface;
use Symfony\Component\Console\Style\SymfonyStyle;

class <CommandName>Command extends Command
{
    protected function configure(): void
    {
        $this
            ->setName('<modulename>:<action>')
            ->setDescription('<What this command does>');
    }

    protected function execute(InputInterface $input, OutputInterface $output): int
    {
        $io = new SymfonyStyle($input, $output);

        // TODO: implement command logic

        $io->success('Done.');

        return Command::SUCCESS;
    }
}
```

### 3.7 — `config/services.yml` (only if has Symfony console command)

```yaml
services:
    agencetourix.<modulename>.<commandaction>:
        class: PrestaShop\Module\<PascalCaseName>\Command\<CommandName>Command
        tags:
            - { name: 'console.command' }
```

### 3.8 — `views/templates/hook/` (only if has front-end templates)

Create a placeholder template `views/templates/hook/display.tpl`:

```smarty
{**
 * Template for <MODULE_NAME>
 *}

<div class="invx-<modulename>">
    {* TODO: add your template content here *}
</div>
```

Also create `views/css/front/` and `views/js/front/` empty directories with a placeholder `index.php` in each (same security redirect as the root `index.php`).

## Step 4 — Post-generation checklist

After all files are written, tell the user:

1. The full list of files created and their paths
2. That `logo.png` must be added manually (PrestaShop requires it — 32x32px PNG)
3. Remind them to run `composer install` inside the module directory if they added dependencies
4. If a console command was added, remind them to clear the Symfony cache: `php bin/console cache:clear`
5. Remind them to install the module in the PrestaShop back-office or via `php bin/console prestashop:module install <modulename>`

## Conventions to always respect

- Author is always `Agencetourix`
- Min PS version is `8.0` for new modules
- PHP min version is `>=8.1.0` in composer.json
- `declare(strict_types=1)` in every PHP file
- Namespace pattern: `PrestaShop\Module\<PascalCaseName>\` (e.g. `invxfoo` → `PrestaShop\Module\InvxFoo\`)
- Module class name = module directory name = `$this->name` (all identical, lowercase)
- `isUsingNewTranslationSystem()` always returns `true`
- Config key constants are UPPER_SNAKE_CASE and stored as class constants
- Always use `$this->registerHook()` in `install()` and `$this->unregisterHook()` in `uninstall()`
- Clean up `Configuration::deleteByName()` entries in `uninstall()` when config values are used
