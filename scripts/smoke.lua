-- Run with: nvim --headless -u NONE -i NONE -l scripts/smoke.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local sandbox = vim.fn.tempname()
vim.fn.mkdir(sandbox, "p")
vim.env.NVIM_LOG_FILE = sandbox .. "/nvim.log"
for _, name in ipairs { "config", "data", "state", "cache" } do
  vim.env["XDG_" .. name:upper() .. "_HOME"] = sandbox .. "/" .. name
end
vim.env.KULALA_CORE_LICENSE_TOKEN = nil
vim.opt.rtp = { root, vim.fn.stdpath("data") .. "/site", vim.env.VIMRUNTIME }
vim.opt.packpath = {}
vim.o.swapfile = false

local errors = {}
vim.notify = function(message, level)
  if level == vim.log.levels.ERROR then table.insert(errors, tostring(message)) end
end
vim.fn.inputsecret = function()
  error("Unexpected license prompt")
end

local function compile(output)
  vim.fn.mkdir(vim.fn.fnamemodify(output, ":h"), "p")
  local source = root .. "/lua/tree-sitter/src"
  local result = vim
    .system({
      "cc",
      "-shared",
      "-fPIC",
      "-I" .. source,
      source .. "/parser.c",
      "-o",
      output,
    }, { text = true })
    :wait()
  assert(result.code == 0, result.stderr)
end

if vim.env.KULALA_TREESITTER_PATH then
  -- Exercise a cold parser installation using the supplied nvim-treesitter.
  vim.opt.rtp:prepend(vim.env.KULALA_TREESITTER_PATH)
  if vim.env.KULALA_SMOKE_MIGRATE == "1" then
    -- Reproduce a shared .dylib and incompatible queries from a newer release.
    local site = vim.fn.stdpath("data") .. "/site"
    compile(site .. "/parser/kulala_http.dylib")
    vim.fn.mkdir(site .. "/queries/kulala_http", "p")
    vim.fn.writefile({ "(not_a_v5_node) @error" }, site .. "/queries/kulala_http/highlights.scm")
    vim.fn.mkdir(vim.fn.stdpath("state") .. "/kulala", "p")
    vim.fn.writefile({ '{"parser_ver":"newer-release"}' }, vim.fn.stdpath("state") .. "/kulala/settings.json")
  end
else
  -- Use the bundled generated C parser without downloading any dependencies.
  compile(sandbox .. "/runtime/parser/kulala_http.so")
  vim.opt.rtp:prepend(sandbox .. "/runtime")
end

local uv = vim.uv
local server = assert(uv.new_tcp())
assert(server:bind("127.0.0.1", 0))
local seen = {}
assert(server:listen(16, function(err)
  assert(not err, err)
  local socket = assert(uv.new_tcp())
  assert(server:accept(socket))
  local data = ""
  socket:read_start(function(read_err, chunk)
    assert(not read_err, read_err)
    if not chunk then return end
    data = data .. chunk
    local header_end = data:find("\r\n\r\n", 1, true)
    if not header_end then return end
    local length = tonumber(data:lower():match("content%-length: (%d+)")) or 0
    local body = data:sub(header_end + 4)
    if #body < length then return end
    socket:read_stop()
    local method, path = data:match("^(%S+) (%S+)")
    table.insert(seen, { method = method, path = path, body = body })
    local large = path == "/large" or path == "/oversized"
    local response = large and string.rep("x", path == "/large" and 40000 or 10 * 1024 * 1024 + 1)
      or vim.json.encode { method = method, body = body, ok = true }
    local content_type = large and "text/plain" or "application/json"
    socket:write(
      "HTTP/1.1 200 OK\r\nContent-Type: "
        .. content_type
        .. "\r\nX-Standalone: yes\r\n"
        .. "Connection: close\r\nContent-Length: "
        .. #response
        .. "\r\n\r\n"
        .. response,
      function()
        socket:close()
      end
    )
  end)
end))
local base = "http://127.0.0.1:" .. server:getsockname().port

local kulala = require("kulala")
local logger = require("kulala.logger")
local log = logger.log
logger.log = function(message, level, opts)
  if level == vim.log.levels.ERROR then table.insert(errors, tostring(message)) end
  return log(message, level, opts)
end
kulala.setup { ui = { max_response_size = 10 * 1024 * 1024 } }
assert(next(vim.treesitter.language.inspect("kulala_http")), "Bundled parser was not installed")
assert(vim.treesitter.query.get("kulala_http", "highlights"), "Bundled highlight queries were not loaded")
if vim.env.KULALA_SMOKE_MIGRATE == "1" then
  assert(require("kulala.db").settings.parser_ver == "0.2.2", "Parser migration was not saved")
  assert(
    vim.fn.filereadable(vim.fn.stdpath("data") .. "/site/parser/kulala_http.so") == 1,
    "Shared parser from the newer release was not rebuilt"
  )
end
local db = require("kulala.db")

local function contents(buf)
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end

local function request(method, path, body, extension)
  kulala.close()
  vim.cmd.enew()
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_name(buf, sandbox .. "/request-" .. (#seen + 1) .. "." .. (extension or "http"))
  local lines = { method .. " " .. base .. path, "Content-Type: application/json", "", body or "" }
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.fn.writefile(lines, vim.api.nvim_buf_get_name(buf))
  vim.bo.modified = false
  vim.cmd("setfiletype " .. (extension or "http"))
  assert(vim.treesitter.get_parser(buf, "kulala_http"):parse()[1], "HTTP syntax tree was not parsed")
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  local before = #db.global_data.responses
  kulala.run()
  assert(
    vim.wait(10000, function()
      local response = db.global_data.responses[before + 1]
      return response and response.code ~= -1 and vim.fn.bufnr("kulala://ui") > 0
    end),
    "Request timed out: " .. table.concat(errors, "\n")
  )
  local response = db.global_data.responses[before + 1]
  assert(response.code == 0 and response.response_code == 200, vim.inspect(response))
  return buf, response
end

local input, response = request("GET", "/get")
assert(response.json.ok and response.json.method == "GET")
local ui = vim.fn.bufnr("kulala://ui")
assert(contents(ui):find('"GET"', 1, true), "GET body missing from UI")
kulala.toggle_view()
assert(contents(ui):lower():find("x-standalone: yes", 1, true), "Response headers missing")
kulala.toggle_view()
assert(contents(ui):find('"GET"', 1, true), "Body toggle failed")
vim.api.nvim_set_current_buf(input)
kulala.inspect()
assert(contents(vim.fn.bufnr("kulala://inspect")):find(base .. "/get", 1, true), "Inspect failed")
for _, win in ipairs(vim.api.nvim_list_wins()) do
  if vim.api.nvim_win_get_config(win).relative ~= "" then vim.api.nvim_win_close(win, true) end
end

_, response = request("POST", "/post", '{"hello":"standalone"}', "rest")
assert(response.json.method == "POST")
assert(vim.json.decode(response.json.body).hello == "standalone", "POST payload changed")
_, response = request("GET", "/large")
assert(#response.body == 40000, "10 MiB response limit was not respected")
_, response = request("GET", "/oversized")
assert(response.body:find("The size of response is >", 1, true), "Oversized response was not limited")
assert(#seen == 4, "Unexpected HTTP request count")
assert(package.loaded["kulala.backend"] == nil, "Unexpected core backend")
assert(#errors == 0, table.concat(errors, "\n"))
server:close()
print("PASS: GET, POST, HTTP/REST, inspect, headers/body toggle, 10 MiB limit; no core or token")
