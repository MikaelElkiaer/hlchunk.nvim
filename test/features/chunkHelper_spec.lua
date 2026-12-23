local assert = require("luassert")
local chunkHelper = require("hlchunk.utils.chunkHelper")

describe("indentHelper", function()
    it("calc function happy path", function()
        local str, col, leftcol, expect_res, expect_offset
        local testCaseList = {
            { str = "----", col = 0, leftcol = 0, render_res = "----", offset = 0 },
            { str = "----", col = 1, leftcol = 0, render_res = "----", offset = 1 },
            { str = "────", col = 1, leftcol = 0, render_res = "────", offset = 1 },
            { str = "────", col = 0, leftcol = 2, render_res = "──", offset = 0 },
            { str = "────", col = 0, leftcol = 3, render_res = "─", offset = 0 },
            { str = "────", col = 0, leftcol = 4, render_res = "", offset = 0 },
            { str = "────", col = 4, leftcol = 4, render_res = "────", offset = 0 },
            { str = "────", col = 4, leftcol = 5, render_res = "───", offset = 0 },
            { str = "────", col = 8, leftcol = 4, render_res = "────", offset = 4 },
        }

        for _, testCase in ipairs(testCaseList) do
            str = testCase.str
            col = testCase.col
            leftcol = testCase.leftcol
            expect_res = testCase.render_res
            expect_offset = testCase.offset

            local render_res, render_offset = chunkHelper.calc(str, col, leftcol)
            assert.equals(render_res, expect_res)
            assert.equals(render_offset, expect_offset)
        end
    end)

    it("utf8Split happy path", function()
        local inputList = {
            { input = "a", res = { "a" } },
            { input = "ab", res = { "a", "b" } },
            { input = "你好", res = { "你", "好" } },
            { input = "你好a", res = { "你", "好", "a" } },
            { input = "你好a你", res = { "你", "好", "a", "你" } },
            { input = "a好a你", res = { "a", "好", "a", "你" } },
            { input = "────", res = { "─", "─", "─", "─" } },
        }

        for _, testCase in ipairs(inputList) do
            local res = chunkHelper.utf8Split(testCase.input)
            assert.same(res, testCase.res)
        end
    end)

    it("rangeFromTo happy path", function()
        local inputList = {
            { from = 1, to = 3, res = { 1, 2, 3 } },
            { from = 1, to = 3, step = 1, res = { 1, 2, 3 } },
            { from = 1, to = 3, step = 2, res = { 1, 3 } },
            { from = 1, to = 4, step = 2, res = { 1, 3 } },
            { from = 1, to = 3, step = -1, res = {} },
            { from = 3, to = 1, step = -1, res = { 3, 2, 1 } },
        }

        for _, testCase in ipairs(inputList) do
            local res = chunkHelper.rangeFromTo(testCase.from, testCase.to, testCase.step)
            assert.same(res, testCase.res)
        end
    end)

    it("shallowCmp happy path", function()
        local inputList = {
            { t1 = { 1, 2, 3 }, t2 = { 1, 2, 3 }, res = true },
            { t1 = { 1, 2, 3 }, t2 = { 1, 2, 4 }, res = false },
            { t1 = { 1, 2, 3 }, t2 = { 1, 2 }, res = false },
            { t1 = { "a", "b", "c" }, t2 = { "a", "b", "c" }, res = true },
            { t1 = { "a", "b", "c" }, t2 = { "a", "b", "d" }, res = false },
            { t1 = { "a", "b", "c" }, t2 = { "a", "b" }, res = false },
            { t1 = { "你好", "你好" }, t2 = { "你好", "你好" }, res = true },
            { t1 = { "你好", "你好" }, t2 = { "你好", "你好1" }, res = false },
            { t1 = { true, false }, t2 = { 1, false }, res = false },
            { t1 = { { 1, 2 }, 3 }, t2 = { { 1, 2 }, 3 }, res = false },
            { t1 = {}, t2 = { 1 }, res = false },
            { t1 = { 1 }, t2 = {}, res = false },
            { t1 = {}, t2 = {}, res = true },
        }

        for _, testCase in ipairs(inputList) do
            local res = chunkHelper.shallowCmp(testCase.t1, testCase.t2)
            assert.equals(res, testCase.res)
        end
    end)
end)

describe("chunkHelper.get_chunk_range with treesitter", function()
    -- Neovim does not bundle a YAML parser
    local has_yaml = #vim.api.nvim_get_runtime_file("parser/yaml.*", false) > 0
    local bufnr

    before_each(function()
        bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_set_current_buf(bufnr)
    end)

    after_each(function()
        vim.api.nvim_buf_delete(bufnr, { force = true })
    end)

    ---@return number, number
    local function range_at(row, col, indent_scope)
        local _, scope = chunkHelper.get_chunk_range({
            pos = { bufnr = bufnr, row = row, col = col },
            use_treesitter = true,
            indent_scope = indent_scope,
        })
        return scope.start, scope.finish
    end

    local test_yaml = has_yaml and it or pending
    test_yaml("leaves a dedented trailing comment out of the block before it", function()
        vim.bo[bufnr].filetype = "yaml"
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
            "root:",
            "  a:",
            "    x: 1",
            "    y: 2",
            "  # about b",
            "  b:",
            "    z: 3",
        })
        vim.treesitter.get_parser(bufnr, "yaml"):parse()

        assert.same({ 1, 3 }, { range_at(2, 4) })
        -- the comment belongs to root, not to a
        assert.same({ 0, 6 }, { range_at(4, 2) })
    end)

    test_yaml("shows the block a key belongs to, not the one it opens", function()
        vim.bo[bufnr].filetype = "yaml"
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "root:", "  a:", "    x: 1", "  b: 2" })
        vim.treesitter.get_parser(bufnr, "yaml"):parse()

        assert.same({ 0, 3 }, { range_at(1, 2, true) })
        -- off by default: the block the key opens
        assert.same({ 1, 2 }, { range_at(1, 2) })
    end)

    local has_python = #vim.api.nvim_get_runtime_file("parser/python.*", false) > 0
    local test_python = has_python and it or pending
    test_python("splits an if statement at its elif and else clauses", function()
        vim.bo[bufnr].filetype = "python"
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
            "def f():",
            "    if a:",
            "        x()",
            "",
            "    elif b:",
            "        y()",
            "    else:",
            "        z()",
        })
        vim.treesitter.get_parser(bufnr, "python"):parse()

        assert.same({ 0, 7 }, { range_at(1, 4, true) }) -- on if: the function
        assert.same({ 1, 2 }, { range_at(2, 8, true) }) -- in if body: the if branch
        assert.same({ 0, 7 }, { range_at(4, 4, true) }) -- on elif: the function
        assert.same({ 4, 5 }, { range_at(5, 8, true) }) -- in elif body: the elif branch
        assert.same({ 6, 7 }, { range_at(7, 8, true) }) -- in else body: the else branch
        -- off by default: the whole if statement
        assert.same({ 1, 7 }, { range_at(2, 8) })
    end)

    it("keeps the block a line opens when it has a closing line", function()
        vim.bo[bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
            "local function f()",
            "  if x then",
            "    y()",
            "  end",
            "end",
        })
        vim.treesitter.get_parser(bufnr, "lua"):parse()

        assert.same({ 1, 3 }, { range_at(1, 2, true) })
    end)
end)
