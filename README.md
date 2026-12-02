# Kulala standalone fork

This fork maintains the standalone request engine from upstream **v5.3.4**
(`6656c9d332735ca6a27725e0fb45a1715c4372d9`). It executes HTTP requests with
cURL and does not use `kulala-core` or require a Kulala license token.
The upstream license and copyright notices are preserved in [LICENSE](LICENSE).

Use the `standalone` branch explicitly. This fork retains upstream history;
newer upstream branches and tags may depend on the separate core. Its initial
scope is v5.3.4 functionality and compatibility fixes, without later feature
backports. Existing request authentication headers and OAuth credentials are
still supported independently of Kulala product licensing.

## Install with lazy.nvim

Requires Neovim 0.10+ and cURL. Install nvim-treesitter and a C compiler to build
the bundled HTTP parser. On Unix, the included generated C parser is compiled
directly with `cc`; a tree-sitter CLI is also supported when `cc` is unavailable.
Optional v5.3.4 features retain their original tool
requirements (for example Node.js/npm for JavaScript request scripts).

```lua
{
  "KoichaDev/kulala.nvim",
  branch = "standalone",
  version = false,
  dependencies = { "nvim-treesitter/nvim-treesitter" },
  ft = { "http", "rest" },
  opts = {
    ui = { max_response_size = 10 * 1024 * 1024 },
  },
  keys = {
    { "<leader>Rr", function() require("kulala").run() end, desc = "Run request" },
    { "<leader>Ri", function() require("kulala").inspect() end, desc = "Inspect request" },
    { "<leader>Rt", function() require("kulala").toggle_view() end, desc = "Toggle headers/body" },
  },
}
```

When switching from a newer core-based version, restart Neovim so its Lua
modules and parser are reloaded. Do not copy newer core-specific options such
as `kulala_core` or `session.restore` into this version's configuration.

## Standalone validation

```sh
nvim --headless -u NONE -i NONE -l scripts/smoke.lua
```

The smoke test creates isolated configuration/data/cache directories, clears
the license-token environment variable, compiles the bundled parser with `cc`,
and serves real HTTP responses on a temporary localhost port. It checks GET,
JSON POST, `.http`/`.rest`, inspection, headers/body switching, and response-size
limits, without downloading a core. To also exercise a cold parser installation
through an existing nvim-treesitter checkout:

```sh
KULALA_TREESITTER_PATH=/path/to/nvim-treesitter \
  nvim --headless -u NONE -i NONE -l scripts/smoke.lua
```

Add `KULALA_SMOKE_MIGRATE=1` to test migration from a shared parser and queries
left by a newer release. The standalone branch rebuilds an outdated parser and
prioritizes its bundled queries.

CI covers the standalone HTTP workflow, cold parser installation, migration,
and Lua formatting. The broader upstream suite remains available through
`scripts/tests.sh`; it has additional tool and JavaScript dependency requirements.

The original v5.3.4 documentation follows below. References to upstream releases,
websites, or their current documentation may describe a newer core-based version.

---

<div align="center">

![Kulala Logo](logo.svg)

# kulala.nvim

[![Made with love](assets/badge-made-with-love.svg)](https://github.com/mistweaverco/kulala.nvim/graphs/contributors)
[![GitHub release (latest by date)](https://img.shields.io/github/v/release/mistweaverco/kulala.nvim?style=for-the-badge)](https://github.com/mistweaverco/kulala.nvim/releases/latest)
[![Discord](assets/badge-discord.svg)](https://discord.gg/QyVQmfY4Rt)

[![Main status](https://img.shields.io/github/actions/workflow/status/mistweaverco/kulala.nvim/tests.yml?label=main&branch=main&style=for-the-badge)](https://github.com/mistweaverco/kulala.nvim/actions/workflows/tests.yml)
[![Develop status](https://img.shields.io/github/actions/workflow/status/mistweaverco/kulala.nvim/tests.yml?branch=develop&label=develop&style=for-the-badge)](https://github.com/mistweaverco/kulala.nvim/actions/workflows/tests.yml)

[Requirements](https://neovim.getkulala.net/docs/getting-started/requirements) • [Install](#install) • [Usage](https://neovim.getkulala.net/docs/usage) • [HTTP File Spec](https://neovim.getkulala.net/docs/usage/http-file-spec) • [Kulala GH Action](https://github.com/mistweaverco/kulala-github-action)

<p></p>

A fully-featured REST Client Interface for Neovim.

Kulala is swahili for "rest" or "relax".

It allows you to make HTTP requests from within Neovim.

<p></p>

![demo](./assets/demo.gif)

<p></p>

## Features
  
Protocols: HTTP, GRPC, GraphQL, WebSocket, Streaming

Specs: HTTP File Spec and IntelliJ HTTP Client compliant

Variables: Environment, Document, Request, Dynamic, Prompt, `http-client.env` files

Importing and running requests from external `*.http` files

Importing and saving request/response data to/from external files

JS and Lua scripting: Pre-request, Post-request, Conditional, Inline, External

Authentication: Basic, Bearer, Digest, NTLM, OAuth2, Negotiate, AWS, SSL

Response formatting and live filtering

Assertions, automated testing and reporting

Built-in LSP completion and formatting

Import/export to/from Postman, OpenAPI, Bruno

CLI tooling and CI hooks

Scratchpad: for making requests

100% Compatibility with IntelliJ HTTP Client

# •

Together with our standalone products [Kulala Language Server](https://github.com/mistweaverco/kulala-ls) and [Kulala Formatter](https://github.com/mistweaverco/kulala-fmt), we aim to provide the best REST Client experience on the web without leaving your favourite editor!

# ••

Kulala team loves feature requests and feedback, so if you have any ideas or suggestions, please let us know!  
We will be happy to implement them ❤️

</div>

## Install

> [!WARNING]
> Requires Neovim 0.10.0+ and cURL.
>
> See [requirements](https://neovim.getkulala.net/docs/getting-started/requirements).

Via [lazy.nvim](https://github.com/folke/lazy.nvim):

### Configuration

```lua
require("lazy").setup({
  {
    "mistweaverco/kulala.nvim",
    keys = {
      { "<leader>Rs", desc = "Send request" },
      { "<leader>Ra", desc = "Send all requests" },
      { "<leader>Rb", desc = "Open scratchpad" },
    },
    ft = {"http", "rest"},
    opts = {
      global_keymaps = false,
      global_keymaps_prefix = "<leader>R",
      kulala_keymaps_prefix = "",
    },
  },
})
```

> [!NOTE]
> By default global keymaps are disabled, change to `global_keymaps = true` to get a complete set of key mappings for Kulala. Check the [keymaps documentation](https://neovim.getkulala.net/docs/getting-started/keymaps) for details.

See complete [configuration options](https://neovim.getkulala.net/docs/getting-started/configuration-options) for more information.

## Honorable mentions

### rest.nvim

For getting this project started.

This project was heavily inspired by the idea of having a REST client in Neovim.

The actual state of [rest.nvim](https://github.com/rest-nvim/rest.nvim)
as archived kicked off the development of kulala.nvim.

### curl.nvim

If you want a simple scratchpad for making HTTP requests,
check out [curl.nvim](https://github.com/oysandvik94/curl.nvim)

It's very different to this project, but it's a great tool for making
HTTP requests from within Neovim and maybe just your cup of tea.

### httpbin.org

For providing a great service for testing HTTP requests and
making it in all the kulala examples.

Thanks for making it easy to test and develop this plugin.

[restnvim-unarchived-post]: https://github.com/rest-nvim/rest.nvim/issues/398#issue-2442747909
