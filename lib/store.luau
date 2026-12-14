--!strict
-- The objective store (design D6): one JSON value under kv key "state". Every change re-reads the
-- stored state, applies itself and writes it back, so changes other windows saved are kept.

local Dates = require("./dates")
local Review = require("./review")
local Text = require("./text")

local M = {}

M.TITLE_MAX = 120
M.NOTE_MAX = 200

export type Objective = {
	id: string,
	title: string,
	done: boolean,
	priority: number,
	created: number,
	done_at: number?,
	note: string?,
	due: string?,
	tags: { string },
	tabs: { number },
	-- Once done: when it is next reviewed, and how (review-done-objectives, design D1).
	review: Review.Schedule?,
}

export type PaneSnap = { pane: number, title: string, kind: string }

export type TabSnap = {
	label: string,
	session: number,
	session_name: string,
	position: number,
	window: string,
	seen: number,
	panes: { PaneSnap },
}

export type ViewState = {
	scope: string, -- "all" or "session"
	tag: string?,
	done_open: boolean,
	-- Pane rows the user opened; every other live row starts folded (design R3).
	expanded: { [string]: boolean },
}

-- A chat, saved while it ran so its tab can be resumed after it closes (resume-omp-chats, design D3;
-- resume-more-agents, design D3).
export type AgentSession = {
	agent: string, -- "omp", "claude", "codex" or "agy"
	session: string, -- the chat's file
	cwd: string, -- the chat's folder
	seen: number, -- when it was saved
}

-- A session id as Claude, Codex and Antigravity name their files: 8-4-4-4-12 hex digits (a pattern).
M.UUID = "%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x"
local UUID = M.UUID

-- How each agent's chat file ends (resume-more-agents, design D1, D3). omp's sit directly in a folder
-- under a `sessions` folder, where subagents' sit a level deeper; Claude's transcripts in a folder
-- under `projects`; Codex's rollouts in a dated folder under `sessions`; Antigravity's conversations
-- under `conversations`. The last three capture the session id Resume types.
local SHAPES: { [string]: string } = {
	omp = "/sessions/[^/]+/[^/]+%.jsonl$",
	claude = "/projects/[^/]+/(" .. UUID .. ")%.jsonl$",
	codex = "/sessions/%d%d%d%d/%d%d/%d%d/rollout%-[^/]*%-(" .. UUID .. ")%.jsonl$",
	agy = "/conversations/(" .. UUID .. ")%.db$",
}

-- Whether `file` is a chat file of `agent` the plugin may save and resume: an absolute path with no
-- control characters, shaped as that agent's files are.
function M.chat_file_ok(agent: any, file: any): boolean
	local shape = if type(agent) == "string" then SHAPES[agent] else nil
	if shape == nil or type(file) ~= "string" or string.sub(file, 1, 1) ~= "/" or string.find(file, "%c") ~= nil then
		return false
	end
	return string.match(file, shape) ~= nil
end

-- The session id Resume types for a Claude, Codex or Antigravity chat: the one its file is named by.
-- nil for omp, which resumes from the file itself, and for a file of the wrong shape.
function M.chat_id(a: AgentSession): string?
	if a.agent == "omp" or not M.chat_file_ok(a.agent, a.session) then
		return nil
	end
	return string.match(a.session, SHAPES[a.agent])
end

local function valid_session(a: any): boolean
	return type(a) == "table" and M.chat_file_ok(a.agent, a.session) and type(a.cwd) == "string"
end

-- Configure's defaults for new objectives (custom-order-and-direct-controls, design D8), and how
-- open and done objectives are sorted (sort-button, design D1): "own" (the user's order), "priority"
-- or "created" (newest first) for the open ones; "recent" (the most recently done first), "priority",
-- "created" or "review" (the soonest next review first) for the Done group (done-sort-button, D1).
export type Settings = {
	start_priority: number, -- 0..3
	new_place: string, -- "top" or "bottom"
	sort: string,
	done_sort: string,
}

export type State = {
	version: number,
	next_id: number,
	-- The open objectives' custom order is their order in this list (custom-order-and-direct-controls,
	-- design D1); done records keep their slots, which only Undo reads.
	objectives: { Objective },
	-- True once the list holds the custom order; absent before 0.17.0, whose order was computed.
	ordered: boolean?,
	tabs: { [string]: TabSnap },
	-- Saved sessions by pane id (design D3).
	agents: { [string]: AgentSession },
	view: ViewState,
	settings: Settings,
}

local KEY = "state"
local VERSION = 1

local array = tern.json.array

local function default_settings(): Settings
	return { start_priority = 3, new_place = "top", sort = "priority", done_sort = "priority" }
end

local function default(): State
	return {
		version = VERSION,
		next_id = 1,
		objectives = array({}),
		ordered = true,
		tabs = {},
		agents = {},
		view = { scope = "all", done_open = false, expanded = {} },
		settings = default_settings(),
	}
end

-- The order open objectives had before 0.17.0: priority, then due date (none last), then created,
-- then id. Only the migration below uses it (design D1).
local function legacy_before(a: Objective, b: Objective): boolean
	if a.priority ~= b.priority then
		return a.priority < b.priority
	end
	if a.due ~= b.due then
		if a.due == nil then
			return false
		elseif b.due == nil then
			return true
		end
		return (a.due :: string) < (b.due :: string)
	end
	if a.created ~= b.created then
		return a.created < b.created
	end
	return a.id < b.id
end

-- Puts the open records into the old computed order, in the slots open records hold, so done records
-- stay where they are. Every read before the first write derives the same order (design D1).
local function migrate_order(s: State)
	local open: { Objective } = {}
	local slots: { number } = {}
	for i, o in s.objectives do
		if not o.done then
			table.insert(open, o)
			table.insert(slots, i)
		end
	end
	table.sort(open, legacy_before)
	for k, i in slots do
		s.objectives[i] = open[k]
	end
	s.ordered = true
end

-- Tags lists as JSON arrays and fills absent fields, so a stored state always has every field.
local function normalize(raw: any): State
	if raw == nil then
		return default()
	end
	if type(raw) ~= "table" or raw.version ~= VERSION then
		error("objectives: stored state has an unsupported version (" .. tostring(type(raw) == "table" and raw.version) .. ")")
	end
	local s = raw :: State
	s.next_id = s.next_id or 1
	s.objectives = array(s.objectives or {})
	for _, o in s.objectives do
		o.tags = array(o.tags or {})
		o.tabs = array(o.tabs or {})
		o.priority = o.priority or 3
		o.done = o.done == true
		-- Done before 0.10.0: scheduled as if marked done on its done date, so it is due the day
		-- after; with no done date, today (design D1).
		if o.done and type(o.review) ~= "table" then
			o.review = if o.done_at ~= nil
				then Review.start(Dates.day_of(o.done_at))
				else Review.start(Dates.add(Dates.today(), -1))
		elseif not o.done and o.review ~= nil and type(o.review) ~= "table" then
			-- An open record keeps a table schedule only after "Keep review" (reopen-done-objectives,
			-- design D3); anything else would reach Review.resume.
			o.review = nil
		end
	end
	s.tabs = s.tabs or {}
	for _, t in s.tabs do
		t.panes = array(t.panes or {})
	end
	-- Absent before 0.9.0; an older plugin keeps it, since every change writes back the whole state.
	-- Only omp chats: Claude sessions saved by 0.9.0 to 0.10.0 go at the next write (design D3).
	local agents: { [string]: AgentSession } = {}
	if type(s.agents) == "table" then
		for key, a in s.agents do
			if valid_session(a) then
				agents[key] = a
			end
		end
	end
	s.agents = agents
	-- Rebuilt from the known fields only, so 0.4.0's `collapsed` list goes at the next write (design R3).
	local v = (s.view or {}) :: any
	s.view = {
		scope = if v.scope == "session" then "session" else "all",
		tag = if type(v.tag) == "string" then v.tag else nil,
		done_open = v.done_open == true,
		expanded = if type(v.expanded) == "table" then v.expanded else {},
	}
	-- Absent before 0.17.0 (design D8): Configure's defaults, with anything invalid replaced.
	local set = (s.settings or {}) :: any
	local start = set.start_priority
	-- Absent before 0.27.0 (sort-button, design D1): 0.24.0–0.26.0 stored `sort_priority`, Off
	-- meaning the user's order; anything else reads as the default, by priority.
	local sort = if set.sort == "own" or set.sort == "priority" or set.sort == "created"
		then set.sort
		elseif set.sort_priority == false then "own"
		else "priority"
	s.settings = {
		start_priority = if type(start) == "number" and start >= 0 and start <= 3 and start % 1 == 0 then start else 3,
		new_place = if set.new_place == "bottom" then "bottom" else "top",
		sort = sort,
		-- Absent before 0.29.0 (done-sort-button, design D1): the open method, Your order read as the
		-- most recently done first, so the Done group keeps the order it had.
		done_sort = if set.done_sort == "recent" or set.done_sort == "priority" or set.done_sort == "created" or set.done_sort == "review"
			then set.done_sort
			elseif sort == "own" then "recent"
			else sort,
	}
	if s.ordered ~= true then
		migrate_order(s)
	end
	return s
end

function M.read(): State
	return normalize(tern.kv.get(KEY))
end

-- Re-reads the state, runs `fn` on it and stores the result unless `fn` returns false.
function M.mutate(fn: (State) -> boolean?): State
	local s = M.read()
	if fn(s) ~= false then
		tern.kv.set(KEY, s)
	end
	return s
end

function M.find(s: State, id: string): Objective?
	for _, o in s.objectives do
		if o.id == id then
			return o
		end
	end
	return nil
end

-- The open objectives in the order the graph lists them (sort-button, design D2): the list's own
-- order, the user's; by priority first, or by creation time, newest first, with the list's order
-- breaking ties. `held` gives the priority to sort by while badge clicks hold the order
-- (sort-by-priority, design D3); an objective it lacks sorts by its own. `pinned`, the objective
-- "＋ New objective" or ⌥N just created, comes first whatever the method (pin-new-objective, D3).
function M.open_in_order(s: State, held: { [string]: number }?, pinned: string?): { Objective }
	local list: { Objective } = {}
	local index: { [string]: number } = {}
	for _, o in s.objectives do
		if not o.done then
			table.insert(list, o)
			index[o.id] = #list
		end
	end
	local by = s.settings.sort
	if by == "priority" then
		local hold = held or {}
		-- Ties go by list index, so the result doesn't rest on table.sort being stable.
		table.sort(list, function(a, b)
			local pa, pb = hold[a.id] or a.priority, hold[b.id] or b.priority
			if pa ~= pb then
				return pa < pb
			end
			return index[a.id] < index[b.id]
		end)
	elseif by == "created" then
		table.sort(list, function(a, b)
			local ca, cb = a.created or 0, b.created or 0
			if ca ~= cb then
				return ca > cb
			end
			return index[a.id] < index[b.id]
		end)
	end
	if pinned ~= nil then
		for i, o in list do
			if o.id == pinned then
				table.remove(list, i)
				table.insert(list, 1, o)
				break
			end
		end
	end
	return list
end

-- Sorts done objectives, in place, as the Done group lists them, by its own method
-- (done-sort-button, design D2): the most recently done first; by priority first, by creation time,
-- newest first, or by the next review, the soonest first, as `YYYY-MM-DD` strings compare. `held`
-- is open_in_order's.
function M.sort_done(s: State, list: { Objective }, held: { [string]: number }?)
	local by = s.settings.done_sort
	local hold = held or {}
	table.sort(list, function(a, b)
		if by == "priority" then
			local pa, pb = hold[a.id] or a.priority, hold[b.id] or b.priority
			if pa ~= pb then
				return pa < pb
			end
		elseif by == "created" then
			local ca, cb = a.created or 0, b.created or 0
			if ca ~= cb then
				return ca > cb
			end
		elseif by == "review" then
			-- normalize gives every done record a schedule; one without would come last.
			local ra, rb = a.review, b.review
			if (ra == nil) ~= (rb == nil) then
				return rb == nil
			end
			if ra ~= nil and rb ~= nil and ra.due ~= rb.due then
				return ra.due < rb.due
			end
		end
		local ta, tb = a.done_at or 0, b.done_at or 0
		if ta ~= tb then
			return ta > tb
		end
		return a.id < b.id
	end)
end

-- A search's words, lowercased (search-and-tab-marks, design D2); nil when the text holds none.
function M.search_words(text: string): { string }?
	local words: { string } = {}
	for word in string.gmatch(string.lower(text), "%S+") do
		table.insert(words, word)
	end
	return if #words > 0 then words else nil
end

-- Whether every word occurs in the objective's title, side note or "#tag"s, ignoring case (D2).
-- A plain find, so ".", "%" and "(" are just characters.
function M.matches(o: Objective, words: { string }): boolean
	local parts = { o.title, o.note or "" }
	for _, tag in o.tags do
		table.insert(parts, "#" .. tag)
	end
	local text = string.lower(table.concat(parts, "\n"))
	for _, word in words do
		if string.find(text, word, 1, true) == nil then
			return false
		end
	end
	return true
end

-- ---- input rules ----

-- A trimmed one-line title of at most 120 characters, or nil when blank.
function M.clean_title(input: string): string?
	local t = Text.one_line(input)
	if t == "" then
		return nil
	end
	return (Text.cut(t, M.TITLE_MAX))
end

-- A one-line note of at most 200 characters, or nil (no note) when blank.
function M.clean_note(input: string): string?
	local t = Text.one_line(input)
	if t == "" then
		return nil
	end
	return (Text.cut(t, M.NOTE_MAX))
end

-- A tag: lowercase, trimmed, runs of spaces as one hyphen; nil when blank.
function M.clean_tag(input: string): string?
	local t = string.lower(Text.one_line(input))
	t = string.gsub(t, " ", "-")
	t = string.gsub(t, "^#+", "")
	if t == "" then
		return nil
	end
	return t
end

-- Every tag some objective holds, sorted.
function M.all_tags(s: State): { string }
	local seen, out = {}, {}
	for _, o in s.objectives do
		for _, tag in o.tags do
			if not seen[tag] then
				seen[tag] = true
				table.insert(out, tag)
			end
		end
	end
	table.sort(out)
	return out
end

-- ---- tab snapshots (design D8) ----

-- A snapshot can promote a running terminal only on evidence from this invocation of the command.
export type TabFacts = {
	label: string,
	session: number,
	session_name: string,
	position: number,
	rows: { { pane: number, title: string, kind: string, info: { running: any? }?, chat: { agent: string?, file: string? }? } },
}

local function snapshot(t: TabFacts, window: string, now: number, agents: { [string]: AgentSession }): TabSnap
	local panes: { PaneSnap } = array({})
	for _, r in t.rows do
		local kind = r.kind
		local chat = r.chat
		if kind == "terminal" and r.info ~= nil and r.info.running ~= nil and chat ~= nil
			and (chat.agent == "claude" or chat.agent == "agy") then
			local a = agents[tostring(r.pane)]
			if a ~= nil and a.agent == chat.agent and a.session == chat.file then
				kind = "agent"
			end
		end
		table.insert(panes, { pane = r.pane, title = r.title, kind = kind })
	end
	return {
		label = t.label,
		session = t.session,
		session_name = t.session_name,
		position = t.position,
		window = window,
		seen = now,
		panes = panes,
	}
end

local function same(a: TabSnap, b: TabSnap): boolean
	if a.label ~= b.label or a.session ~= b.session or a.session_name ~= b.session_name or a.position ~= b.position or a.window ~= b.window or #a.panes ~= #b.panes then
		return false
	end
	for i, p in a.panes do
		local q = b.panes[i]
		if p.pane ~= q.pane or p.title ~= q.title or p.kind ~= q.kind then
			return false
		end
	end
	return true
end

-- ---- objective changes; each returns what it did, or nil when the objective is gone ----

-- A new objective takes Configure's starting priority and place (design D1, D8): "top" puts it first
-- in the list, "bottom" last.
function M.create(title: string, tab: number?, facts: TabFacts?, window: string?): string?
	local clean = M.clean_title(title)
	if clean == nil then
		return nil
	end
	local id = ""
	M.mutate(function(s)
		id = "o" .. s.next_id
		s.next_id += 1
		local record: Objective = {
			id = id,
			title = clean,
			done = false,
			priority = s.settings.start_priority,
			created = os.time(),
			tags = array({}),
			tabs = array(if tab ~= nil then { tab } else {}),
		}
		if s.settings.new_place == "bottom" then
			table.insert(s.objectives, record)
		else
			table.insert(s.objectives, 1, record)
		end
		if tab ~= nil and facts ~= nil then
			s.tabs[tostring(tab)] = snapshot(facts, window or "", os.time(), s.agents)
		end
		return true
	end)
	return id
end

local function change(id: string, fn: (Objective, State) -> boolean?): boolean
	local found = false
	M.mutate(function(s)
		local o = M.find(s, id)
		if o == nil then
			return false
		end
		found = true
		return fn(o, s)
	end)
	return found
end

function M.rename(id: string, title: string): boolean
	local clean = M.clean_title(title)
	if clean == nil then
		return false
	end
	return change(id, function(o)
		o.title = clean
		return true
	end)
end

-- Moves open objective `id` to just before or after open objective `target` (design D1, D2). Other
-- records keep their order, hidden ones included. False when either is gone or done, or they are one.
function M.move(id: string, target: string, where: string): boolean
	local moved = false
	M.mutate(function(s)
		if id == target then
			return false
		end
		local from: number? = nil
		for i, o in s.objectives do
			if o.id == id then
				from = i
			end
		end
		local record = if from ~= nil then s.objectives[from] else nil
		if record == nil or record.done then
			return false
		end
		table.remove(s.objectives, from :: number)
		local at: number? = nil
		for i, o in s.objectives do
			if o.id == target and not o.done then
				at = i
			end
		end
		if at == nil then
			return false
		end
		table.insert(s.objectives, if where == "after" then at + 1 else at, record)
		moved = true
		return true
	end)
	return moved
end

-- Frozen ids behind a displayed action, never titles or display positions (batch-objective-actions D3).
export type Targets = { ids: { [string]: boolean }, count: number }

type Completed = {
	kind: "done",
	at: number,
	count: number,
	reviews: { [string]: { before: Review.Schedule?, after: Review.Schedule } },
}

type Removed = {
	kind: "removed",
	ids: { [string]: boolean },
	items: { { index: number, record: Objective } },
	tabs: { [string]: TabSnap },
	agents: { [string]: AgentSession },
}

export type Saved = Completed | Removed

-- Validate the entire set on the fresh read before touching a single record. The indices are in
-- stored order, even for a range selected backwards under a different sort.
local function locate(s: State, targets: Targets, done: boolean): { number }?
	local indices: { number } = {}
	for i, o in s.objectives do
		if targets.ids[o.id] then
			if o.done ~= done then
				return nil
			end
			table.insert(indices, i)
		end
	end
	return if #indices > 0 and #indices == targets.count then indices else nil
end

function M.mark_done(targets: Targets): Completed?
	local saved: Completed? = nil
	M.mutate(function(s)
		local indices = locate(s, targets, false)
		if indices == nil then
			return false
		end
		local at = os.time()
		local day = Dates.day_of(at)
		local change: Completed = { kind = "done", at = at, count = #indices, reviews = {} }
		for _, i in indices do
			local o = s.objectives[i]
			local before = o.review
			local after = if before ~= nil then Review.resume(before, day) else Review.start(day)
			change.reviews[o.id] = { before = before, after = after }
			o.done = true
			o.done_at = at
			o.review = after
		end
		saved = change
		return true
	end)
	return saved
end

-- Reopens a done objective (reopen-done-objectives, design D2): it goes last in the list, so it is
-- the last open objective, and loses its done time; its schedule stays only with `keep`. Links and
-- other fields stay. An open one is left alone. Returns false when it is gone.
function M.reopen(id: string, keep: boolean): boolean
	local found = false
	M.mutate(function(s)
		for i, o in s.objectives do
			if o.id == id then
				found = true
				if not o.done then
					return false
				end
				table.remove(s.objectives, i)
				o.done = false
				o.done_at = nil
				if not keep then
					o.review = nil
				end
				table.insert(s.objectives, o)
				return true
			end
		end
		return false
	end)
	return found
end

-- Rates a done objective whose review is due on `today`; returns false when it is gone.
function M.rate(id: string, grade: Review.Grade, today: Dates.Day): boolean
	return change(id, function(o)
		if not o.done or o.review == nil or not Review.is_due(o.review, today) then
			return false
		end
		o.review = Review.rate(o.review, grade, today)
		return true
	end)
end

function M.cycle_priority(id: string): boolean
	return change(id, function(o)
		-- Up one step, P0 wrapping back to P3 (raise-priority-in-place D1).
		o.priority = (o.priority + 3) % 4
		return true
	end)
end

function M.set_note(id: string, note: string): boolean
	local clean = M.clean_note(note)
	return change(id, function(o)
		o.note = clean
		return true
	end)
end

-- `due` must already be a valid `YYYY-MM-DD` (Dates.parse), or nil to clear it.
function M.set_due(id: string, due: string?): boolean
	return change(id, function(o)
		o.due = due
		return true
	end)
end

-- Adds `tag` when the objective lacks it, removes it when it has it.
function M.toggle_tag(id: string, tag: string): boolean
	return change(id, function(o)
		local idx = table.find(o.tags, tag)
		if idx ~= nil then
			table.remove(o.tags, idx)
		else
			table.insert(o.tags, tag)
			table.sort(o.tags)
		end
		return true
	end)
end

function M.add_tag(id: string, tag: string): boolean
	return change(id, function(o)
		if table.find(o.tags, tag) ~= nil then
			return false
		end
		table.insert(o.tags, tag)
		table.sort(o.tags)
		return true
	end)
end

-- Check the final survivors once. When erasing objectives, save each lost snapshot and its
-- chat references before the next render drops orphan sessions.
local function drop_orphans(s: State, removed: Removed?)
	local linked: { [string]: boolean } = {}
	for _, o in s.objectives do
		for _, tab in o.tabs do
			linked[tostring(tab)] = true
		end
	end
	for key, snap in s.tabs do
		if not linked[key] then
			if removed ~= nil then
				removed.tabs[key] = snap
				for _, p in snap.panes do
					local pane = tostring(p.pane)
					if s.agents[pane] ~= nil then
						removed.agents[pane] = s.agents[pane]
					end
				end
			end
			s.tabs[key] = nil
		end
	end
end

-- Delete requires open records; Remove requires done ones. Compact in place instead of shifting
-- the tail once per removed record.
function M.remove(targets: Targets, done: boolean): Removed?
	local saved: Removed? = nil
	M.mutate(function(s)
		local indices = locate(s, targets, done)
		if indices == nil then
			return false
		end
		local change: Removed = { kind = "removed", ids = targets.ids, items = {}, tabs = {}, agents = {} }
		local list = s.objectives
		local dest = indices[1]
		for i = dest, #list do
			local o = list[i]
			if targets.ids[o.id] then
				table.insert(change.items, { index = i, record = o })
			else
				list[dest] = o
				dest += 1
			end
		end
		for _ = dest, #list do
			table.remove(list)
		end
		drop_orphans(s, change)
		saved = change
		return true
	end)
	return saved
end

local function same_review(a: Review.Schedule?, b: Review.Schedule): boolean
	return a ~= nil and a.due == b.due and a.interval == b.interval and a.ease == b.ease and a.reps == b.reps
end

local function undo_done(s: State, saved: Completed): boolean
	local found: { Objective } = {}
	for _, o in s.objectives do
		local change = saved.reviews[o.id]
		if change ~= nil then
			if not o.done or o.done_at ~= saved.at or not same_review(o.review, change.after) then
				return false
			end
			table.insert(found, o)
		end
	end
	if #found ~= saved.count then
		return false
	end
	-- A note or link edited in another window since completion is still current.
	for _, o in found do
		o.done = false
		o.done_at = nil
		o.review = saved.reviews[o.id].before
	end
	return true
end

local function undo_removed(s: State, saved: Removed): boolean
	local list = s.objectives
	for _, o in list do
		if saved.ids[o.id] then
			return false
		end
	end
	-- Merge backwards so unread survivors aren't overwritten. If other records have since gone,
	-- restore positions beyond the new end together at the tail, in their original order.
	local n = #saved.items
	for i = #list + n, 1, -1 do
		if n == 0 then
			break
		end
		local item = saved.items[n]
		if item.index >= i then
			list[i] = item.record
			n -= 1
		else
			list[i] = list[i - n]
		end
	end
	for key, snap in saved.tabs do
		if s.tabs[key] == nil then
			s.tabs[key] = snap
		end
	end
	for key, agent in saved.agents do
		if s.agents[key] == nil then
			s.agents[key] = agent
		end
	end
	return true
end

function M.restore(saved: Saved): boolean
	local restored = false
	M.mutate(function(s)
		restored = if saved.kind == "done" then undo_done(s, saved) else undo_removed(s, saved)
		return restored
	end)
	return restored
end

-- ---- tab links ----

-- Links `id` to `tab` when it isn't, unlinks it when it is; records the tab's snapshot on linking.
-- Done objectives' links change the same way (custom-order-and-direct-controls, design D10). Returns
-- "linked", "unlinked", or nil when the objective is gone.
function M.toggle_link(id: string, tab: number, facts: TabFacts?, window: string): string?
	local result: string? = nil
	change(id, function(o, s)
		local idx = table.find(o.tabs, tab)
		if idx ~= nil then
			table.remove(o.tabs, idx)
			drop_orphans(s, nil)
			result = "unlinked"
		else
			table.insert(o.tabs, tab)
			result = "linked"
			if facts ~= nil then
				s.tabs[tostring(tab)] = snapshot(facts, window, os.time(), s.agents)
			end
		end
		return true
	end)
	return result
end

-- Brings the snapshots of linked live tabs up to date; writes only when one changed.
function M.refresh_snapshots(s: State, live: { [number]: TabFacts }, window: string)
	local stale: { [string]: TabSnap } = {}
	local any = false
	local now = os.time()
	for _, o in s.objectives do
		for _, tab in o.tabs do
			local key = tostring(tab)
			local facts = live[tab]
			if facts ~= nil and stale[key] == nil then
				local fresh = snapshot(facts, window, now, s.agents)
				local old = s.tabs[key]
				if old == nil or not same(old, fresh) then
					stale[key] = fresh
					any = true
				end
			end
		end
	end
	if not any then
		return
	end
	M.mutate(function(fresh_state)
		for key, snap in stale do
			fresh_state.tabs[key] = snap
		end
		return true
	end)
	for key, snap in stale do
		s.tabs[key] = snap
	end
end

-- ---- saved chats (resume-closed-agents D3, resume-omp-chats D3, resume-more-agents D3) ----

-- A session saved this recently is kept even when its pane is neither live nor in a snapshot yet:
-- a resumed chat's new pane is listed only after the call that opened it (design D6).
local FRESH_S = 10

-- Saved sessions whose pane is neither in `live` nor a row of a snapshot: nothing could resume them.
local function orphan_sessions(s: State, live: { [number]: boolean }): { string }
	local in_snap: { [string]: boolean } = {}
	for _, snap in s.tabs do
		for _, p in snap.panes do
			in_snap[tostring(p.pane)] = true
		end
	end
	local now = os.time()
	local out = {}
	for key, entry in s.agents do
		local pane = tonumber(key)
		if not in_snap[key] and (pane == nil or not live[pane]) and now - (entry.seen or 0) > FRESH_S then
			table.insert(out, key)
		end
	end
	return out
end

local function same_session(a: AgentSession?, b: AgentSession): boolean
	return a ~= nil and a.agent == b.agent and a.session == b.session and a.cwd == b.cwd
end

-- Saves `found` (sessions by pane id) and drops orphans; writes only when something changes.
-- `s` is the render's or caller's copy, kept in step with what was written.
function M.save_sessions(s: State, found: { [string]: AgentSession }, live: { [number]: boolean })
	local changed = #orphan_sessions(s, live) > 0
	for key, entry in found do
		if not same_session(s.agents[key], entry) then
			changed = true
		end
	end
	if not changed then
		return
	end
	local fresh = M.mutate(function(st)
		for key, entry in found do
			if not same_session(st.agents[key], entry) then
				st.agents[key] = entry
			end
		end
		for _, key in orphan_sessions(st, live) do
			st.agents[key] = nil
		end
		return true
	end)
	s.agents = fresh.agents
end

-- The new tab a closed tab's chats were resumed into takes its place (design D6): every objective
-- linking `old` links `new` instead, in the same place; `old`'s snapshot and saved sessions go; and
-- `moved` (sessions by their new pane ids) is saved, so the new tab can be resumed again.
function M.adopt(old: number, new: number, moved: { [string]: AgentSession })
	M.mutate(function(s)
		for _, o in s.objectives do
			local i = table.find(o.tabs, old)
			if i ~= nil then
				if table.find(o.tabs, new) ~= nil then
					table.remove(o.tabs, i)
				else
					o.tabs[i] = new
				end
			end
		end
		local snap = s.tabs[tostring(old)]
		if snap ~= nil then
			for _, p in snap.panes do
				s.agents[tostring(p.pane)] = nil
			end
		end
		s.tabs[tostring(old)] = nil
		for key, entry in moved do
			s.agents[key] = entry
		end
		return true
	end)
end

-- ---- view settings ----

function M.set_view(fn: (ViewState) -> boolean?)
	M.mutate(function(s)
		return fn(s.view)
	end)
end

-- Configure's new-objective defaults (design D8); `fn` returns false when nothing changed.
function M.set_settings(fn: (Settings) -> boolean?)
	M.mutate(function(s)
		return fn(s.settings)
	end)
end

return M
