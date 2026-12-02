local Fs = require("kulala.utils.fs")
local Logger = require("kulala.logger")

local M = {}

local parser_name = "kulala_http"
local filetypes = { "http", "rest" }
local parser_exts = { "so", "dylib", "dll" }
local install_error =
  "Failed to install kulala_http parser. Please check your nvim-treesitter setup or install by other means."

local parser_path = Fs.get_plugin_path { "..", "tree-sitter" }

local function get_parser_ver()
  local ts = Fs.read_json(parser_path .. "/tree-sitter.json") or {}
  return ts.metadata and ts.metadata.version
end

local function is_parser_ver_current()
  return require("kulala.db").settings.parser_ver == get_parser_ver()
end

local function register_parser()
  -- Prefer the bundled grammar rebuilt as .so over older .dylib installations.
  local path = vim.api.nvim_get_runtime_file("parser/" .. parser_name .. ".so", false)[1]
  local ok, loaded = pcall(vim.treesitter.language.add, parser_name, path and { path = path } or {})
  if not ok or not loaded then
    Logger.error(install_error)
    return false
  end
  vim.treesitter.language.register(parser_name, filetypes)
  return true
end

local function append_parser_path_to_rtp()
  -- Keep the queries paired with this fork's grammar ahead of shared queries.
  vim.opt.rtp:prepend(parser_path)
end

local function save_parser_ver()
  require("kulala.db").settings:write { parser_ver = get_parser_ver() }
end

local function handle_install_result(is_installed)
  if is_installed then
    if register_parser() then save_parser_ver() end
  else
    Logger.error(install_error)
  end
end

local function compile_bundled_parser(install_dir)
  if vim.fn.has("win32") == 1 or vim.fn.executable("cc") ~= 1 then
    Logger.error("Install tree-sitter CLI or a C compiler (cc) to build the bundled kulala_http parser.")
    return false
  end

  vim.fn.mkdir(install_dir, "p")
  local source = vim.fs.joinpath(parser_path, "src")
  local output = vim.fs.joinpath(install_dir, parser_name .. ".so")
  local temporary = output .. "." .. vim.fn.getpid()
  local result = vim
    .system({
      "cc",
      "-shared",
      "-fPIC",
      "-I" .. source,
      source .. "/parser.c",
      "-o",
      temporary,
    }, { text = true })
    :wait(30000)
  if result.code ~= 0 then
    vim.fn.delete(temporary)
    Logger.error("Failed to compile the bundled kulala_http parser: " .. (result.stderr or ""))
    return false
  end
  local ok, err = vim.uv.fs_rename(temporary, output)
  if not ok then
    vim.fn.delete(temporary)
    Logger.error("Failed to install the bundled kulala_http parser: " .. tostring(err))
  end
  return ok ~= nil
end

local function setup_nvim_treesitter_main()
  local ts_config = require("nvim-treesitter.config")

  local install_dir = vim.fs.joinpath(vim.fn.stdpath("data"), "site")
  vim.opt.rtp:prepend(install_dir)

  local function register_parser_config()
    require("nvim-treesitter.parsers").kulala_http = {
      install_info = {
        path = parser_path,
        generate = false,
        generate_from_json = false,
        queries = "queries/kulala_http",
      },
    }
  end

  vim.api.nvim_create_autocmd("User", {
    pattern = "TSUpdate",
    callback = register_parser_config,
  })

  register_parser_config()

  if vim.fn.executable("tree-sitter") == 0 then
    local installed = compile_bundled_parser(ts_config.get_install_dir("parser"))
    append_parser_path_to_rtp()
    return handle_install_result(installed)
  end

  -- A parser from a newer Kulala release must be replaced, not just detected.
  local installed = require("nvim-treesitter").install({ parser_name }, { force = true }):wait(30000)
  append_parser_path_to_rtp()
  if not installed then return handle_install_result(false) end
  handle_install_result(vim.tbl_contains(ts_config.get_installed("parsers"), parser_name))
end

local function setup_nvim_treesitter_master()
  local parsers = require("nvim-treesitter.parsers")

  local parser_config = parsers.get_parser_configs()
  parser_config.kulala_http = {
    install_info = {
      url = parser_path,
      files = { "src/parser.c" },
      generate_requires_npm = false,
      requires_generate_from_grammar = false,
    },
    filetype = "http",
  }

  require("nvim-treesitter.install").commands.TSInstallSync["run!"](parser_name)
  handle_install_result(parsers.has_parser(parser_name))
end

local function setup_with_nvim_treesitter()
  local parsers = vim.F.npcall(require, "nvim-treesitter.parsers")

  if not parsers then
    return Logger.warn(
      "Nvim-treesitter not found. The kulala_http parser is required for syntax highlighting and formatting."
    )
  end

  if parsers.get_parser_configs then
    setup_nvim_treesitter_master()
  else
    setup_nvim_treesitter_main()
  end
end

local function get_nvim_treesitter_install_dirs()
  local dirs = {}

  -- main branch install location
  table.insert(dirs, vim.fs.joinpath(vim.fn.stdpath("data"), "site", "parser"))

  -- master branch install location (uses nvim-treesitter config or package path)
  local ts_configs = vim.F.npcall(require, "nvim-treesitter.configs")
  if ts_configs and ts_configs.get_parser_install_dir then
    local ts_dir = ts_configs.get_parser_install_dir()
    if ts_dir then table.insert(dirs, ts_dir) end
  end

  return dirs
end

local function is_installed_by_nvim_treesitter()
  for _, dir in ipairs(get_nvim_treesitter_install_dirs()) do
    for _, ext in ipairs(parser_exts) do
      local parser_file = vim.fs.joinpath(dir, parser_name .. "." .. ext)
      if vim.uv.fs_stat(parser_file) then return true end
    end
  end
  return false
end

local function has_kulala_parser()
  -- Do not load a stale shared parser while deciding whether to rebuild it.
  for _, ext in ipairs(parser_exts) do
    if #vim.api.nvim_get_runtime_file("parser/" .. parser_name .. "." .. ext, true) > 0 then return true end
  end

  return false
end

M.set_kulala_parser = function()
  append_parser_path_to_rtp()

  local is_current = is_parser_ver_current()
  local needs_install = (is_installed_by_nvim_treesitter() and not is_current) or not has_kulala_parser()
  if needs_install then return setup_with_nvim_treesitter() end

  if register_parser() and not is_current then save_parser_ver() end
end

return M
