--!strict
-- In-app RydeME Driver wallet. Ride earnings stay here until the driver
-- withdraws them to the BuckMe bank account.
local U = require("rydeme/core/util")
local P = require("rydeme/career/profiles")

local M = {}

local LIMIT = 999999999
local VERSION = 1
local MAX_ENTRIES = 100
local BANK = 0x545AA73A
local CALL, log = U.call, U.log

export type Entry = {
    id: number,
    kind: string,
    amount: number,
    date: string,
    after: number,
    service: string?,
    ref: number?,
}
type Pending = { amount: number, date: string }
type Account = {
    version: number,
    balance: number,
    nextId: number,
    entries: { Entry },
    pending: Pending?,
}

local function copy(value: any): any
    if type(value) ~= "table" then
        return value
    end
    local result = {}
    for k, v in value do
        result[k] = copy(v)
    end
    return result
end

local function same(a: any, b: any): boolean
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    for k, v in a do
        if not same(v, b[k]) then
            return false
        end
    end
    for k in b do
        if a[k] == nil then
            return false
        end
    end
    return true
end

local function clock(field: string): number
    local ok, value = CALL(field, "->i32")
    if ok and type(value) == "number" then
        return value
    end
    return 0
end

local function now_date(): string
    return string.format("%04d-%02d-%02d   %02d:%02d",
        clock("CLOCK::GET_CLOCK_YEAR"), clock("CLOCK::GET_CLOCK_MONTH") + 1,
        clock("CLOCK::GET_CLOCK_DAY_OF_MONTH"), clock("CLOCK::GET_CLOCK_HOURS"), clock("CLOCK::GET_CLOCK_MINUTES"))
end

local function prefix(): string
    return if P.id == 1 and P.revision(1) == 0 then "" else "p" .. P.id .. "_" .. P.revision(P.id) .. "_"
end

local function account_key(): string
    return "rdyeme_wallet_v1_" .. prefix()
end

local function empty(): Account
    return { version = VERSION, balance = 0, nextId = 1, entries = {} }
end

local function parse(raw: any): Account?
    if raw == nil then
        return empty()
    end
    if type(raw) ~= "table" or raw.version ~= VERSION then
        return nil
    end
    local balance = raw.balance
    if type(balance) ~= "number" or balance % 1 ~= 0 or balance < 0 or balance > LIMIT then
        return nil
    end
    local nextId = raw.nextId
    if type(nextId) ~= "number" or nextId % 1 ~= 0 or nextId < 1 then
        return nil
    end
    local rawEntries = raw.entries
    if type(rawEntries) ~= "table" or #rawEntries > MAX_ENTRIES then
        return nil
    end
    local entries: { Entry } = {}
    local lastId = 0
    for _, entry in ipairs(rawEntries) do
        if type(entry) ~= "table" then
            return nil
        end
        local id, kind, amount, date, after = entry.id, entry.kind, entry.amount, entry.date, entry.after
        if type(id) ~= "number" or id % 1 ~= 0 or id < 1 or id <= lastId then
            return nil
        end
        if kind ~= "ride" and kind ~= "withdrawal" then
            return nil
        end
        if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > LIMIT then
            return nil
        end
        if type(date) ~= "string" or #date > 24 or type(after) ~= "number" or after % 1 ~= 0
            or after < 0 or after > LIMIT then
            return nil
        end
        local service, ref = entry.service, entry.ref
        if service ~= nil and (type(service) ~= "string" or #service > 32) then
            return nil
        end
        if ref ~= nil and (type(ref) ~= "number" or ref % 1 ~= 0 or ref < 0) then
            return nil
        end
        lastId = id
        table.insert(entries, { id = id, kind = kind, amount = amount, date = date, after = after, service = service, ref = ref })
    end
    if nextId <= lastId then
        return nil
    end
    local rawPending = raw.pending
    local pending: Pending? = nil
    if rawPending ~= nil then
        if type(rawPending) ~= "table" or type(rawPending.amount) ~= "number" or rawPending.amount % 1 ~= 0
            or rawPending.amount < 1 or rawPending.amount > LIMIT or type(rawPending.date) ~= "string"
            or #rawPending.date > 24 then
            return nil
        end
        pending = { amount = rawPending.amount, date = rawPending.date }
    end
    return { version = VERSION, balance = balance, nextId = nextId, entries = entries, pending = pending }
end

local function ensure(): Account?
    local ok, raw = pcall(vise.storage.get, account_key())
    if not ok then
        return nil
    end
    return parse(raw)
end

local function store(key: string, value: Account): boolean
    local ok, done = pcall(vise.storage.set, key, copy(value))
    if not ok or done == false then
        return false
    end
    local read, raw = pcall(vise.storage.get, key)
    return read and same(raw, value)
end

local function add_entry(target: Account, entry: Entry)
    while #target.entries >= MAX_ENTRIES do
        table.remove(target.entries, 1)
    end
    table.insert(target.entries, entry)
end

local function resolved(name: string): boolean
    local native = (vise :: any).native
    if native and type(native.resolve) == "function" then
        local ok, hash = pcall(native.resolve, name)
        return ok and type(hash) == "string" and hash ~= ""
    end
    return false
end

-- Withdraw through the game's own BuckMe transaction when VISE exposes it.
local function bank_credit(amount: number): (number?, string?)
    if resolved("VISE::_BANK_CREDIT") then
        local ok, result = CALL("VISE::_BANK_CREDIT", "i64->i64", amount)
        if not ok or type(result) ~= "number" then
            return nil, "unknown"
        end
        if result < 0 then
            return nil, "unavailable"
        end
        if result % 1 ~= 0 or result > amount then
            return nil, "unknown"
        end
        return result, nil
    end
    -- Older VISE hosts keep the direct bank write with room and balance checks.
    local okr, room = CALL("VISE::_BANK_ROOM", "->i64")
    if not okr or type(room) ~= "number" or room % 1 ~= 0 or room < 0 then
        return nil, "unavailable"
    end
    if room <= 0 then
        return 0, nil
    end
    local okb, before = CALL("VISE::_ADD_CASH", "u32,i64->i64", BANK, 0)
    if not okb or type(before) ~= "number" or before % 1 ~= 0 or before < 0 or before > LIMIT then
        return nil, "unavailable"
    end
    local request = math.min(amount, math.floor(room), LIMIT - before)
    if request <= 0 then
        return 0, nil
    end
    local ok, _ = CALL("VISE::_ADD_CASH", "u32,i64->i64", BANK, request)
    local oka, after = CALL("VISE::_ADD_CASH", "u32,i64->i64", BANK, 0)
    if oka and type(after) == "number" and after % 1 == 0 and after >= 0 and after <= LIMIT then
        local delta = after - before
        if delta == request then
            return request, nil
        end
        if delta == 0 then
            return 0, nil
        end
        if delta > 0 and delta < request then
            return delta, nil
        end
        return nil, "unknown"
    end
    if not ok then
        return nil, "unknown"
    end
    return nil, "unknown"
end

function M.key(): string
    return account_key()
end

function M.reload(): Account?
    return ensure()
end

function M.status(): string
    local a = ensure()
    if not a then
        return "storage"
    end
    if a.pending then
        return "pending"
    end
    return "ok"
end

function M.balance(): number
    local a = ensure()
    return if a then a.balance else 0
end

function M.count(): number
    local a = ensure()
    return if a then #a.entries else 0
end

function M.entry(index: number): Entry?
    local a = ensure()
    if not a or type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #a.entries then
        return nil
    end
    return a.entries[index]
end

-- Newest first. Each row is a copy safe for screens and tests to read.
function M.history(): { Entry }
    local a = ensure()
    local result: { Entry } = {}
    if not a then
        return result
    end
    for i = #a.entries, 1, -1 do
        local entry = a.entries[i]
        table.insert(result, {
            id = entry.id,
            kind = entry.kind,
            amount = entry.amount,
            date = entry.date,
            after = entry.after,
            service = entry.service,
            ref = entry.ref,
        })
    end
    return result
end

function M.canDeposit(amount: number): (boolean, string?)
    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > LIMIT then
        return false, "Wallet capacity unavailable"
    end
    local a = ensure()
    if not a then
        return false, "Wallet storage unavailable"
    end
    if a.pending then
        return false, "Withdrawal pending review"
    end
    if a.balance + amount > LIMIT then
        return false, "Wallet capacity unavailable"
    end
    return true, nil
end

function M.deposit(amount: number, info: any?): (boolean, string?, boolean?)
    if P.dev() then
        return false, "Test mode", false
    end
    local ok, why = M.canDeposit(amount)
    if not ok then
        return false, why, false
    end
    local a = ensure()
    if not a then
        return false, "Wallet storage unavailable", false
    end
    local nextAccount = copy(a) :: Account
    local ref: number? = nil
    local service: string? = nil
    if type(info) == "table" then
        if type(info.ref) == "number" and info.ref % 1 == 0 and info.ref >= 1 then
            ref = info.ref
        end
        if type(info.service) == "string" and #info.service <= 32 then
            service = info.service
        end
    end
    local entry: Entry = {
        id = nextAccount.nextId,
        kind = "ride",
        amount = amount,
        date = now_date(),
        after = nextAccount.balance + amount,
        service = service,
        ref = ref,
    }
    nextAccount.nextId += 1
    nextAccount.balance += amount
    add_entry(nextAccount, entry)
    local key = account_key()
    if not store(key, nextAccount) then
        return false, "Wallet storage unavailable", true
    end
    return true, nil, false
end

function M.withdraw(amount: number?, validate: (() -> boolean)?): (boolean, any, number?)
    local a = ensure()
    if not a then
        return false, "storage"
    end
    if a.pending then
        return false, "pending"
    end
    if P.dev() then
        return false, "test"
    end
    local due = if amount == nil then a.balance else amount
    if type(due) ~= "number" or due % 1 ~= 0 or due < 1 or due > a.balance or due > LIMIT then
        return false, if a.balance <= 0 then "empty" else "amount"
    end
    if type(validate) == "function" and not validate() then
        return false, "changed"
    end
    local key = account_key()
    local date = now_date()
    local pendingState = copy(a) :: Account
    pendingState.pending = { amount = due, date = date }
    if not store(key, pendingState) then
        return false, "storage"
    end
    local accepted, outcome = bank_credit(due)
    if accepted == nil then
        if outcome == "unavailable" then
            local cleared = copy(pendingState) :: Account
            cleared.pending = nil
            if not store(key, cleared) then
                return false, "pending"
            end
            return false, "unavailable"
        end
        log("wallet withdrawal pending review")
        return false, "pending"
    end
    if accepted <= 0 then
        local cleared = copy(pendingState) :: Account
        cleared.pending = nil
        if not store(key, cleared) then
            return false, "pending"
        end
        return false, "full"
    end
    local nextAccount = copy(pendingState) :: Account
    nextAccount.pending = nil
    local entry: Entry = {
        id = nextAccount.nextId,
        kind = "withdrawal",
        amount = accepted,
        date = date,
        after = nextAccount.balance - accepted,
    }
    nextAccount.nextId += 1
    nextAccount.balance -= accepted
    add_entry(nextAccount, entry)
    if not store(key, nextAccount) then
        -- The bank may already hold the money; keep the pending marker that
        -- blocks another withdrawal until the records are reviewed.
        log("wallet withdrawal books not saved; pending review")
        return false, "pending"
    end
    local Journal = require("rydeme/notifications/journal")
    Journal.bankPayment(accepted, nextAccount.balance)
    return true, accepted, nextAccount.balance
end

return M
