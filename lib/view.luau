--!strict
-- Builds the graph's view tree and its edge sheet from the store, the window model and the VM's
-- UI state. Reconciles the window's two selections as it builds the columns. No Tern calls.

local Store = require("./store")
local Model = require("./model")
local Selection = require("./selection")
local Layout = require("./layout")
local Edges = require("./edges")
local Dates = require("./dates")
local Review = require("./review")
local Text = require("./text")
local Keys = require("./keys")

local M = {}

export type Batch = { open: Store.Targets, done: Store.Targets }
export type Confirm = { kind: string, id: string?, where: string?, targets: Store.Targets? }

export type Ui = {
	objective_picks: Selection.Column<string>,
	tab_picks: Selection.Column<number>,
	-- A manual fold overrides temporary expansion until the next tab selection click.
	done_folded: boolean,
	-- The pane the graph was opened from (design P5).
	origin: number?,
	today: Dates.Day,
	-- The type a pane row starts with, and its class (design R4).
	kind: (row: Model.Row) -> (string, string?),
	-- Detail lines for an open live pane row: plain {text, class}, or a message {label, text, tail}
	-- whose text CSS may cut before the tail (design R5).
	details: (row: Model.Row) -> { { text: string, class: string?, label: string?, tail: string? } },
	-- The Undo notice's text after marking done or removing, until it is dropped (review design D6).
	undo: string?,
	-- After marking done: the objective and the count for the notice's "Close <n> tabs"
	-- (close-linked-tabs, design D8).
	undo_close: { id: string, n: number }?,
	-- Review mode: the due done objectives with their rating buttons (review design D4).
	reviewing: boolean,
	-- A live agent block's call: "wait", "replied", "working" or nil (attention-marks-and-titles D3,
	-- working-mark D1).
	attention: (row: Model.Row) -> string?,
	-- The open objective lifted by its grip, until it is dropped or the move ends
	-- (custom-order-and-direct-controls, design D2).
	moving: string?,
	-- The question an action asks in place, if one is showing (custom-order-and-direct-controls, D4):
	-- "close" for an objective's tabs, asked in its bar or in the done notice, "done_tabs" (D11),
	-- "reopen" for a done objective, asked in its bar (reopen-done-objectives, D1), or "tab" for one
	-- tab's trash icon, asked in its header, with the tab id (close-tab-from-node, D3).
	confirm: Confirm?,
	-- While badge clicks hold the order (sort-by-priority, design D3): the priority each open objective
	-- had at the first of them, which the sorted order keeps using until the hold ends.
	held: { [string]: number }?,
	-- The objective "＋ New objective" or ⌥N just created, while it stays selected: first in the open
	-- list and the tab menu, past the tag filter, with a "New" chip (pin-new-objective, D3–D5).
	pinned: string?,
	-- The search's text while one is on (search-and-tab-marks, design D1): objectives that don't match
	-- it are hidden, the selected one excepted (D3).
	search: string?,
}

-- An attention mark: the strongest call, and what makes it: an objective's tab labels, or a tab's
-- pane titles (search-and-tab-marks, design D6).
type Mark = { kind: string, names: { string } }

local MARK_CHIP = { wait = "needs you", replied = "replied", working = "working" }
local MARK_TIP = { wait = "Waiting for input in ", replied = "Unseen reply in ", working = "Working in " }
-- The strongest mark wins (working-mark D2); no call ranks 0.
local RANK: { [string]: number } = { wait = 3, replied = 2, working = 1 }

-- An element as a plain TSP wire node {k, p, c} (tern.d.luau Node), which `cx.canvas:set` takes as
-- is. tern.ui.el would convert every subtree again at each level of nesting: with every row open that
-- doubled the build time (task 3.3). `props` must be a fresh table.
local function el(tag: string, props: { [string]: any }, kids: { Node }?): Node
	props.tag = tag
	return { k = "el", p = props, c = kids } :: any
end

local function span(class: string, text: string, extra: { [string]: any }?): Node
	local props: { [string]: any } = { class = class, text = text }
	if extra ~= nil then
		for k, v in extra do
			props[k] = v
		end
	end
	return el("span", props)
end

-- A canvas that cannot hold the assembled graph still needs working ways to narrow it.
function M.limit(reason: string): Node
	return el("div", { class = "ob-root", key = "root" }, {
		el("div", { class = "ob-head", key = "head" }, {
			span("ob-btn ob-btn-primary ob-searchbtn", "Search", { key = "search", actions = { click = "search=" } }),
			span("ob-btn ob-btn-quiet", "This session", { key = "session", actions = { click = "scope=session" } }),
			span("ob-btn ob-btn-quiet", "Fold Done", { key = "fold", actions = { click = "donegrp=fold" } }),
			span("ob-btn ob-btn-quiet", "Clear selection", { key = "clear", actions = { click = "bg=" } }),
		}),
		el("div", { class = "ob-limit", key = "limit", text = reason .. " Narrow the view to show fewer nodes." }),
	})
end

-- A mark's chip (attention-marks-and-titles D3), first on its node's second line; the tooltip names
-- the tabs or panes behind it.
local function mark_chip(mark: Mark): Node
	return span("ob-chip ob-attchip ob-attchip-" .. mark.kind, MARK_CHIP[mark.kind], {
		key = "att",
		title = MARK_TIP[mark.kind] .. "“" .. table.concat(mark.names, "”, “") .. "”",
	})
end

-- The header's sort button for each method (sort-button, design D3): its name, its tooltip, and the
-- method its click sorts by.
local SORTS: { [string]: { label: string, tip: string, next: string } } = {
	own = { label = "Your order", tip = "In your order · click to sort by priority", next = "priority" },
	priority = { label = "Priority", tip = "Sorted by priority · click to sort newest first", next = "created" },
	created = { label = "Newest", tip = "Sorted newest first · click for your order", next = "own" },
}

-- The open Done group's sort button for each of its methods (done-sort-button, design D3), as SORTS.
local DSORTS: { [string]: { label: string, tip: string, next: string } } = {
	recent = { label = "Recently done", tip = "Most recently done first · click to sort by priority", next = "priority" },
	priority = { label = "Priority", tip = "Sorted by priority · click to sort newest first", next = "created" },
	created = { label = "Newest", tip = "Sorted newest first · click to sort by next review", next = "review" },
	review = { label = "Next review", tip = "Soonest review first · click for the most recently done first", next = "recent" },
}

local function stamp(t: number?): string
	return if t ~= nil then os.date("%Y-%m-%d %H:%M", t) :: string else ""
end

local function tooltip(o: Store.Objective): string
	local parts = { o.title }
	if o.note ~= nil then
		table.insert(parts, o.note)
	end
	table.insert(parts, "Created " .. stamp(o.created))
	if o.done and o.done_at ~= nil then
		table.insert(parts, "Done " .. stamp(o.done_at))
	end
	if o.done and o.review ~= nil then
		table.insert(parts, string.format("Reviewed %d× · next %s", o.review.reps, o.review.due))
	end
	return table.concat(parts, "\n")
end

-- A done objective's review chip (review-done-objectives, design D8): due, or in how many days.
local function review_chip(r: Review.Schedule, today: Dates.Day): Node
	local d = Dates.parse(r.due)
	local n = if d ~= nil then Dates.diff(today, d) else 0
	if n <= 0 then
		return span("ob-chip ob-review-due", "review due")
	end
	return span("ob-chip", string.format("review in %dd", n))
end

local function plural(n: number, word: string): string
	return string.format("%d %s%s", n, word, if n == 1 then "" else "s")
end

-- Tab labels quoted as the attention chip's tooltip quotes them, as a list: “A”; “A” and “B”;
-- “A”, “B” and “C” (mark-closing-tabs D5).
local function quote_list(labels: { string }): string
	local quoted: { string } = {}
	for i, label in labels do
		quoted[i] = "“" .. label .. "”"
	end
	if #quoted <= 1 then
		return quoted[1] or ""
	end
	return table.concat(quoted, ", ", 1, #quoted - 1) .. " and " .. quoted[#quoted]
end

-- The labels of tabs this window holds, in the given order.
local function tab_labels(win: Model.Window, tabs: { number }): { string }
	local out: { string } = {}
	for _, tab in tabs do
		local t = win.tabs[tab]
		if t ~= nil then
			table.insert(out, t.label)
		end
	end
	return out
end

-- The tabs of done objective `o` this window holds that no open objective links, which its "Close
-- n tabs" closes, and how many of its open tabs an open objective keeps (close-linked-tabs D1). The
-- app counts with it again when it closes them.
function M.closable(state: Store.State, win: Model.Window, o: Store.Objective): ({ number }, number)
	local open_links: { [number]: boolean } = {}
	for _, other in state.objectives do
		if not other.done then
			for _, tab in other.tabs do
				open_links[tab] = true
			end
		end
	end
	local tabs: { number } = {}
	local kept = 0
	for _, tab in o.tabs do
		if win.tabs[tab] ~= nil then
			if open_links[tab] then
				kept += 1
			else
				table.insert(tabs, tab)
			end
		end
	end
	return tabs, kept
end

-- What the selected node's action bar offers (design D3): `close` and `kept` count a done objective's
-- tabs, and `ask` turns the bar into a question: "close" for "Close n tabs?" (D4), "reopen" for
-- "Reopen “<title>”?" (reopen-done-objectives, D1). A question takes its own row over the answers
-- (reopen-done-objectives, D1a). `names`: while it asks to close, the tabs it closes, for its
-- tooltip (mark-closing-tabs D5).
type Acts = { close: number, kept: number, ask: string?, names: string? }

local function act_button(key: string, icon: string, label: string, act: string, tip: string): Node
	return el("span", { class = "ob-act ob-act-" .. key, key = key, title = tip, actions = { click = act } }, {
		{ k = "icon", p = { name = icon } } :: any,
		span("ob-act-l", label, { key = "l" }),
	})
end

-- The node's last lines: the bar, or a question's row and the answers under it.
local function action_bar(o: Store.Objective, acts: Acts): { Node }
	if acts.ask == "close" then
		local q = "Close " .. plural(acts.close, "tab") .. "?"
		local shown = q
		local tip = if acts.names ~= nil then "Close " .. acts.names .. "?" else q
		if acts.kept > 0 then
			shown ..= " · " .. acts.kept .. (if acts.kept == 1 then " stays" else " stay") .. " open"
			tip ..= " " .. plural(acts.kept, "tab") .. " linked to an open objective " .. (if acts.kept == 1 then "stays" else "stay") .. " open."
		end
		tip ..= " Closing ends their programs; saved chats come back with Resume."
		return {
			el("div", { class = "ob-askrow", key = "ask", title = tip }, { span("ob-ask", shown, { key = "q" }) }),
			el("div", { class = "ob-acts ob-acts-ask", key = "acts" }, {
				act_button("cfm", "x-circle", "Close", "cfm=", "Close " .. plural(acts.close, "tab")),
				act_button("cfx", "x", "Cancel", "cfx=", "Keep them open"),
			}),
		}
	elseif acts.ask == "reopen" then
		-- "Reopen “" and "”?" stay whole; only the title between them is cut.
		return {
			el("div", {
				class = "ob-askrow",
				key = "ask",
				title = "Reopen “" .. o.title .. "”. Keep review: its schedule carries on when it is done again. Reset review: it starts over.",
			}, {
				span("ob-ask-fix", "Reopen “", { key = "a" }),
				span("ob-ask ob-ask-title", o.title, { key = "t" }),
				span("ob-ask-fix", "”?", { key = "b" }),
			}),
			el("div", { class = "ob-acts ob-acts-ask", key = "acts" }, {
				act_button("rkeep", "history", "Keep review", "rkeep=", "Reopen; when it is done again, its review schedule carries on"),
				act_button("rreset", "eraser", "Reset review", "rreset=", "Reopen and drop its review schedule; done again, it starts over"),
				act_button("cfx", "x", "Cancel", "cfx=", "Keep it done"),
			}),
		}
	end
	local kids: { Node }
	if o.done then
		kids = {
			act_button("note", "note", "Note", "note=" .. o.id, "Side note"),
			act_button("tags", "tag", "Tags", "tags=" .. o.id, "Tags"),
		}
		if acts.close > 0 then
			table.insert(kids, act_button("close", "x-circle", "Close " .. plural(acts.close, "tab"), "close=" .. o.id, "Close its open tabs no open objective links; asks first"))
		end
	else
		kids = {
			act_button("note", "note", "Note", "note=" .. o.id, "Side note"),
			act_button("due", "clock", "Due", "due=" .. o.id, "Due date"),
			act_button("tags", "tag", "Tags", "tags=" .. o.id, "Tags"),
			act_button("del", "trash", "Delete", "del=" .. o.id, "Delete; Undo brings it back"),
		}
	end
	return { el("div", { class = "ob-acts", key = "acts" }, kids) }
end

-- The sort method (sort-button, design D6): newest first, nodes have no grip; by priority, `lifted`,
-- the lifted objective's priority, is the only one whose nodes take its drop (sort-by-priority, D4).
type Sorting = { by: string, lifted: number? }

-- The node's link button (quick-link-button, design D2): the origin's tab it toggles, that tab's
-- label for its tooltip, and whether the objective links it.
type QLink = { tab: number, label: string, on: boolean }

-- `title`: the title's lines (Text.wrap). `mark`: its attention mark, if any (D3). `review`: review
-- mode's node, with Hard, Good and Easy under it (review-done-objectives, design D4). `acts`: the
-- selected node's action bar (custom-order-and-direct-controls, design D3). `lit`: it links the
-- focus tab (highlight-origin-tab-links, design D4). `sorting`: the sort method and the lifted
-- objective's priority. `qlink`: its link button, while the right column shows the origin's tab.
local function objective_node(o: Store.Objective, ui_state: Ui, first: string, title: { string }, mark: Mark?, review: boolean?, acts: Acts?, lit: boolean?, sorting: Sorting, qlink: QLink?): Node
	local picks = ui_state.objective_picks
	local cls = "ob-obj ob-o-" .. o.id .. first
	if #title > 1 then
		cls ..= " ob-n" .. #title
	end
	if Selection.has(picks, o.id) then
		cls ..= " ob-sel"
		if o.id == picks.primary and next(picks.extra) ~= nil then
			cls ..= " ob-primary"
		end
	end
	if acts ~= nil then
		cls ..= " ob-acts-on"
		if acts.ask ~= nil then
			cls ..= " ob-asking"
		end
	end
	if o.done then
		cls ..= " ob-obj-done"
	end
	if review then
		cls ..= " ob-review"
	end
	if lit then
		cls ..= " ob-lit"
	end
	-- Only "needs you" and "replied" ring the node; "working" is its chip alone (working-mark D3).
	if mark ~= nil and mark.kind ~= "working" then
		cls ..= " ob-att-" .. mark.kind
	end
	-- Moving (design D2): open nodes outside review mode have a grip, except newest first, where a move
	-- couldn't show (sort-button, D6); the lifted one is drawn lifted, and every other one takes the
	-- drop on its upper or lower half.
	local movable = not o.done and not review and sorting.by ~= "created"
	if movable and ui_state.moving == o.id then
		cls ..= " ob-lifted"
	end
	local line2: { Node } = {}
	if mark ~= nil then
		table.insert(line2, mark_chip(mark))
	end
	if o.note ~= nil then
		table.insert(line2, span("ob-note", o.note))
	end
	if o.done and o.review ~= nil then
		table.insert(line2, review_chip(o.review, ui_state.today))
	elseif o.due ~= nil and not o.done then
		local text, tone = Dates.chip(o.due, ui_state.today)
		table.insert(line2, span("ob-chip ob-due ob-due-" .. tone, text))
	end
	for _, tag in o.tags do
		table.insert(line2, span("ob-chip ob-tagchip", "#" .. tag))
	end
	local l1: { Node } = {}
	if movable then
		table.insert(l1, el("span", {
			class = "ob-grip",
			key = "grip",
			title = if ui_state.moving == o.id
				then "Put it back"
				elseif sorting.by == "priority" then "Move within P" .. o.priority .. ": click, then click where it goes"
				else "Move: click, then click where it goes",
			actions = { click = "lift=" .. o.id },
		}, { { k = "icon", p = { name = "grip" } } :: any }))
	end
	-- A done box asks whether to reopen (reopen-done-objectives, D1); its own click doesn't select the
	-- card through it, the app selects it to ask in its bar.
	table.insert(l1, span("ob-check" .. (if o.done then " ob-check-on" else ""), if o.done then "✓" else "", {
		key = "done",
		title = if o.done then "Done " .. stamp(o.done_at) .. " · click to reopen" else "Mark done",
		actions = { click = if o.done then "reopen=" .. o.id else "done=" .. o.id },
	}))
	table.insert(l1, span("ob-badge ob-p" .. o.priority, "P" .. o.priority, {
		key = "prio",
		title = "Priority: click to change",
		actions = { click = "prio=" .. o.id },
	}))
	-- The title's lines, one row each (attention-marks-and-titles D1). The creation time, which tells
	-- same-titled objectives apart, follows the last line, clipped only once that line is down to
	-- 3em (creation-time-suffix D2).
	local created = Dates.short(o.created)
	local rows: { Node } = {}
	-- Each line's text renames on a plain click; Shift and ⌘ select as on the card.
	-- No `title` of its own, so hovering shows the card's tooltip with the whole title.
	for i, line in title do
		local row: { Node } = { span("ob-title", line, { key = "title", actions = { click = "ren=" .. o.id } }) }
		if i == #title and created ~= nil then
			table.insert(row, span("ob-created", created, { key = "created" }))
		end
		-- The new objective listed first ends its last line in a "New" chip, after the time, so a
		-- narrow line cuts the chip first (pin-new-objective, D5).
		if i == #title and ui_state.pinned == o.id then
			table.insert(row, span("ob-chip ob-newchip", "New", { key = "new", title = "Just created · listed first while it stays selected" }))
		end
		table.insert(rows, el("div", { class = "ob-tline", key = "t" .. i }, row))
	end
	table.insert(l1, el("div", { class = "ob-name", key = "name" }, rows))
	-- At the line's right end, before a done node's trash icon. Its own click toggles the one link,
	-- as a "Link to" menu row does, so it doesn't select (quick-link-button, D2, D3).
	if qlink ~= nil then
		table.insert(l1, el("span", {
			class = if qlink.on then "ob-qlink ob-qlink-on" else "ob-qlink",
			key = "qlink",
			title = (if qlink.on then "Unlink from “" else "Link to “") .. qlink.label .. "”",
			actions = { click = "lnk=" .. o.id .. ":" .. qlink.tab },
		}, { { k = "icon", p = { name = "link" } } :: any }))
	end
	if o.done then
		table.insert(l1, el("span", { class = "ob-trash", key = "trash", title = "Remove", actions = { click = "rm=" .. o.id } }, {
			{ k = "icon", p = { name = "trash" } } :: any,
		}))
	end
	local lines: { Node } = {
		el("div", { class = "ob-l1", key = "l1" }, l1),
		el("div", { class = "ob-l2", key = "l2" }, line2),
	}
	if review and o.review ~= nil then
		-- Each button names the whole days its rating gives, as obsidian-spaced-repetition does.
		local days = Review.preview(o.review, ui_state.today)
		local row: { Node } = {}
		for _, g in { { "hard", "Hard", days.hard }, { "good", "Good", days.good }, { "easy", "Easy", days.easy } } do
			table.insert(row, span("ob-rate ob-rate-" .. g[1], string.format("%s · %dd", g[2], g[3]), {
				key = g[1],
				title = string.format("%s: next review in %d day%s", g[2], g[3], if g[3] == 1 then "" else "s"),
				actions = { click = "rate=" .. o.id .. ":" .. g[1] },
			}))
		end
		table.insert(lines, el("div", { class = "ob-l3", key = "l3" }, row))
	end
	if acts ~= nil then
		for _, line in action_bar(o, acts) do
			table.insert(lines, line)
		end
	end
	-- By priority, only the lifted objective's priority takes its drop (sort-by-priority, D4).
	if movable and ui_state.moving ~= nil and ui_state.moving ~= o.id and (sorting.by ~= "priority" or sorting.lifted == o.priority) then
		-- Over the node's content, so they take the click; their :hover draws the insertion line.
		table.insert(lines, el("div", { class = "ob-drop ob-drop-top", key = "dropt", actions = { click = "drop=" .. o.id .. ":before" } }))
		table.insert(lines, el("div", { class = "ob-drop ob-drop-bot", key = "dropb", actions = { click = "drop=" .. o.id .. ":after" } }))
	end
	return el("div", { class = cls, key = "o:" .. o.id, title = tooltip(o), actions = { click = "sel=" .. o.id } }, lines)
end

type Shown = { tab: Model.Tab, status: string }

-- The link bar a tab node shows while an objective, open or done, is selected (design P6, D10).
type Link = { unlink: boolean, title: string }

-- `resume`: a closed tab with a saved chat shows "Resume" (resume-omp-chats D4, resume-more-agents
-- D6). `linked`: any objective links it. `asking`: its trash icon's question is open
-- (close-tab-from-node, D3).
-- `mark`: a live tab's attention mark (search-and-tab-marks, D7).
-- `closing`: Close in the question on show would close this tab (mark-closing-tabs D1, D3, D4).
local function tab_node(t: Model.Tab, status: string, first: string, linked_open: boolean, link: Link?, menu: { any }, ui_state: Ui, expanded: { [string]: boolean }, resume: boolean, linked: boolean, asking: boolean, mark: Mark?, closing: boolean): (Node, number)
	local live = status == "live"
	local cls = "ob-tab ob-t-" .. t.id .. first
	if status ~= "live" then
		cls ..= " ob-tab-ghost ob-tab-" .. status
	elseif not linked_open then
		cls ..= " ob-tab-unlinked"
	end
	-- Only "needs you" and "replied" ring the node, as on objective nodes (D7).
	if mark ~= nil and mark.kind ~= "working" then
		cls ..= " ob-tatt-" .. mark.kind
	end
	local picks = ui_state.tab_picks
	if Selection.has(picks, t.id) then
		cls ..= " ob-tsel"
		if t.id == picks.primary and next(picks.extra) ~= nil then
			cls ..= " ob-primary"
		end
	end
	if closing then
		cls ..= " ob-tclosing"
	end
	-- position 0: a ghost with no saved snapshot, so there is no place to name.
	local place = if t.position > 0 then t.session_name .. " · tab " .. t.position else nil
	local where = place or ""
	if status == "closed" then
		where = if place ~= nil then "closed · " .. place else "closed"
	elseif status == "elsewhere" then
		where = if place ~= nil then "other window · " .. place else "other window"
	end
	local th1: { Node }
	if asking then
		-- In place of the label line, same height (close-tab-from-node D3): the question, cut first,
		-- then Cancel, and Close where the icon was.
		local tip = if linked
			then "Closing ends its programs; saved chats come back with Resume."
			else "Closing ends its programs. No objective links it, so it won't show under Closed tabs."
		th1 = {
			span("ob-ask", "Close tab?", { key = "q", title = tip }),
			span("ob-tbtn", "Cancel", { key = "cfx", title = "Keep it open", actions = { click = "cfx=" } }),
			span("ob-tbtn ob-tbtn-close", "Close", { key = "cfm", title = "Close this tab", actions = { click = "cfm=" } }),
		}
	else
		th1 = { span("ob-tlabel", t.label, { key = "label" }) }
		if resume then
			-- Its own click, so the rest of the header still says the tab is closed.
			table.insert(th1, span("ob-resume", "Resume", {
				key = "resume",
				title = "Reopen this tab's chats in a new tab",
				actions = { click = "resume=" .. t.id },
			}))
		end
		if live then
			-- Shown only while the pointer is on the node (close-tab-from-node, D2); its own click
			-- asks, and doesn't jump.
			table.insert(th1, el("span", { class = "ob-trash ob-tclose", key = "tclose", title = "Close this tab; asks first", actions = { click = "tclose=" .. t.id } }, {
				{ k = "icon", p = { name = "trash" } } :: any,
			}))
		end
	end
	-- The second line: the "Closes" chip while a question would close the tab, the mark's chip, then
	-- where the tab is (D7; mark-closing-tabs D4).
	local line2: { Node } = {}
	if closing then
		table.insert(line2, span("ob-chip ob-closechip", "Closes", { key = "closes", title = "This tab closes if you click Close" }))
	end
	if mark ~= nil then
		table.insert(line2, mark_chip(mark))
	end
	table.insert(line2, span("ob-line ob-dim", where, { key = "where" }))
	local head_kids: { Node } = {
		el("div", { class = if asking then "ob-th1 ob-th1-ask" else "ob-th1", key = "th1" }, th1),
		el("div", { class = "ob-tl2", key = "l2" }, line2),
	}
	-- While it asks, a click on the header ends the question instead of selecting the tab (D3).
	local kids: { Node } = {
		el("div", { class = "ob-thead", key = "head", title = t.label, actions = { click = if asking then "cfx=" else "tsel=" .. t.id } }, head_kids),
	}
	local detail_lines = 0
	local holds_origin = false
	for _, r in t.rows do
		local open = live and expanded[tostring(r.pane)] == true
		local kind, kind_cls = ui_state.kind(r)
		local row_kids: { Node } = {
			span("ob-rtype" .. (if kind_cls ~= nil then " " .. kind_cls else ""), kind, { key = "type" }),
			span("ob-rlabel", r.title, { key = "label", title = r.title }),
		}
		if live then
			-- The row's only jump; a click anywhere else on the row opens or folds its details (design R7).
			table.insert(row_kids, el("span", { class = "ob-jump", key = "jump", title = "Go to this pane", actions = { click = "pane=" .. r.pane } }, {
				{ k = "icon", p = { name = "arrow-right" } } :: any,
			}))
		end
		local row_cls = "ob-row ob-r-" .. r.pane
		if live and r.pane == ui_state.origin then
			row_cls ..= " ob-row-origin"
			holds_origin = true
		end
		-- A ghost row has no details; its click selects the tab, as its header's does (select-tab-nodes, D6).
		local row_click = if live then "exp=" .. r.pane else "tsel=" .. t.id
		table.insert(kids, el("div", { class = row_cls, key = "r:" .. r.pane, actions = { click = row_click } }, row_kids))
		if open then
			for i, d in ui_state.details(r) do
				detail_lines += 1
				local key = "d:" .. r.pane .. ":" .. i
				local cls = "ob-detail" .. (if d.class ~= nil then " " .. d.class else "")
				if d.label ~= nil then
					-- Label, a head that CSS cuts with "…" when the line is too narrow, and a tail that
					-- always shows, so the message's beginning and end both stay (design R5).
					local parts: { Node } = {
						span("ob-mlabel", d.label, { key = "l" }),
						span("ob-mhead", d.text, { key = "h" }),
					}
					if d.tail ~= nil and d.tail ~= "" then
						table.insert(parts, span("ob-mtail", d.tail, { key = "t" }))
					end
					local whole = d.label .. " " .. d.text .. (d.tail or "")
					table.insert(kids, el("div", { class = cls .. " ob-d-msg", key = key, title = whole }, parts))
				else
					table.insert(kids, span(cls, d.text, { key = key, title = d.text }))
				end
			end
		end
	end
	if holds_origin then
		cls ..= " ob-origin"
	end
	-- The foot row (select-tab-nodes, D6), below the rows, away from the header, so a near miss doesn't
	-- select the tab: a live tab's "Go to tab" on the left, and while an objective is selected, the
	-- link bar on the right. An empty cell holds a half that has nothing, so each keeps its side.
	if live or link ~= nil then
		local go: Node = if live
			then el("span", { class = "ob-tgo", key = "go", title = "Go to this tab", actions = { click = "tab=" .. t.id } }, {
				{ k = "icon", p = { name = "arrow-right" } } :: any,
				span("ob-tgo-l", "Go to tab", { key = "l" }),
			})
			else el("span", { class = "ob-tcell", key = "go" })
		local bar: Node = if link ~= nil
			then span("ob-linkbar" .. (if link.unlink then " ob-linkbar-on" else ""), if link.unlink then "× Unlink" else "＋ Link", {
				key = "linkbar",
				title = (if link.unlink then "Unlink from “" else "Link to “") .. link.title .. "”",
				actions = { click = "link=" .. t.id },
			})
			else el("span", { class = "ob-tcell", key = "linkbar" })
		table.insert(kids, el("div", { class = "ob-tfoot", key = "foot" }, { go, bar }))
	end
	return el("div", { class = cls, key = "t:" .. t.id, actions = { menu = menu } }, kids), detail_lines
end

-- A closed or elsewhere tab drawn from its snapshot; a link without one (written by hand or lost to
-- a race) still shows, so it can be seen and unlinked.
local function ghost(id: number, snap: Store.TabSnap?, status: string): Model.Tab
	local rows: { Model.Row } = {}
	if snap == nil then
		return { id = id, session = 0, session_name = "", position = 0, label = "Tab " .. id, focus = 0, rows = rows, status = status }
	end
	for _, p in snap.panes do
		table.insert(rows, { pane = p.pane, title = p.title, kind = p.kind, info = nil })
	end
	return {
		id = id,
		session = snap.session,
		session_name = snap.session_name,
		position = snap.position,
		label = snap.label,
		focus = 0,
		rows = rows,
		status = status,
	}
end

-- Only listed, selected objectives participate. Keep these sets separate from the mutable
-- selection so an outstanding question can never silently switch targets on a live refresh.
local function batch_of(picked: { [string]: Store.Objective }): Batch
	local batch: Batch = { open = { ids = {}, count = 0 }, done = { ids = {}, count = 0 } }
	for id, o in picked do
		local group = if o.done then batch.done else batch.open
		group.ids[id] = true
		group.count += 1
	end
	return batch
end

local function same_targets(a: Store.Targets, b: Store.Targets): boolean
	if a.count ~= b.count then
		return false
	end
	for id in a.ids do
		if not b.ids[id] then
			return false
		end
	end
	return true
end

local function batch_bar(batch: Batch, asking: string?): Node
	local open, done = batch.open.count, batch.done.count
	local kids: { Node } = {}
	local function button(key: string, label: string, action: string, style: string)
		table.insert(kids, span("ob-btn ob-batch-" .. key .. " " .. style, label, {
			key = key, actions = { click = action .. "=" },
		}))
	end
	if asking ~= nil then
		local remove = asking == "batch_remove"
		local verb = if remove then "Remove" else "Delete"
		local n = if remove then done else open
		local text = verb .. " " .. plural(n, if remove then "done objective" else "open objective")
			.. (if n == 1 then " and its links?" else " and their links?")
		table.insert(kids, span("ob-batch-label", text, { key = "question" }))
		button("confirm", verb, "batch_confirm", "ob-batch-danger")
		button("cancel", "Cancel", "cfx", "ob-btn-quiet")
	else
		table.insert(kids, span("ob-batch-label", (open + done) .. " selected", { key = "count" }))
		if open > 0 then
			button("complete", "Complete " .. open .. " open", "batch_complete", "ob-btn-primary")
			button("delete", "Delete " .. open .. " open", "batch_delete", "ob-batch-danger")
		end
		if done > 0 then
			button("remove", "Remove " .. done .. " done", "batch_remove", "ob-batch-danger")
		end
	end
	return el("div", { class = "ob-batch", key = "batch" }, kids)
end

export type Built = {
	view: Node,
	batch: Batch?,
	batch_changed: boolean?,
	css: string,
	closed: { number }, -- linked closed tabs shown
	-- The live tabs shown that only done objectives link: "Close n done tabs" closes them
	-- (custom-order-and-direct-controls, design D11).
	done_tabs: { number },
	due: number, -- done objectives due for review under the filters; 0 ends review mode
}

function M.build(state: Store.State, win: Model.Window, ui_state: Ui): Built
	local view_state = state.view
	local objective_picks, tab_picks = ui_state.objective_picks, ui_state.tab_picks

	-- Link facts.
	local linked_open: { [number]: boolean } = {}
	local linked_done: { [number]: boolean } = {}
	local status_of: { [number]: string } = {}
	for _, o in state.objectives do
		for _, tab in o.tabs do
			if o.done then
				linked_done[tab] = true
			else
				linked_open[tab] = true
			end
			if status_of[tab] == nil then
				local snap = state.tabs[tostring(tab)]
				status_of[tab] = Model.status(win, tab, if snap ~= nil then snap.window else nil)
			end
		end
	end

	-- The current session's tabs, live and closed (scope "This session").
	local in_session: { [number]: boolean } = {}
	for tab, st in status_of do
		if st == "live" then
			local t = win.tabs[tab]
			in_session[tab] = t ~= nil and t.session == win.current
		elseif st == "closed" then
			local snap = state.tabs[tostring(tab)]
			in_session[tab] = snap ~= nil and snap.session == win.current
		end
	end

	-- The search's words (search-and-tab-marks, design D2), nil without a search.
	local words = if ui_state.search ~= nil then Store.search_words(ui_state.search) else nil

	local function visible(o: Store.Objective): boolean
		-- The new objective listed first shows whatever the tag (pin-new-objective, D4).
		if view_state.tag ~= nil and o.id ~= ui_state.pinned and table.find(o.tags, view_state.tag) == nil then
			return false
		end
		-- Only the primary stays through a search or scope mismatch.
		if words ~= nil and o.id ~= objective_picks.primary and not Store.matches(o, words) then
			return false
		end
		if view_state.scope == "session" and o.id ~= objective_picks.primary then
			for _, tab in o.tabs do
				if in_session[tab] then
					return true
				end
			end
			return false
		end
		return true
	end

	-- Open objectives in the graph's order, by the sort method, and done ones in the Done group's, by
	-- its own (sort-button, design D2; done-sort-button, D2); filters only leave some out.
	local open_list, done_list = {}, {}
	for _, o in Store.open_in_order(state, ui_state.held, ui_state.pinned) do
		if visible(o) then
			table.insert(open_list, o)
		end
	end
	for _, o in state.objectives do
		if o.done and visible(o) then
			table.insert(done_list, o)
		end
	end
	Store.sort_done(state, done_list, ui_state.held)

	-- Review mode's list (review-done-objectives, design D4): the done objectives the filters show whose
	-- review is due, the longest due first, then the most recently done. An empty list is normal mode.
	local due_list: { Store.Objective } = {}
	for _, o in done_list do
		if o.review ~= nil and Review.is_due(o.review, ui_state.today) then
			table.insert(due_list, o)
		end
	end
	table.sort(due_list, function(a, b)
		local da, db = (a.review :: Review.Schedule).due, (b.review :: Review.Schedule).due
		if da ~= db then
			return da < db
		end
		local ta, tb = a.done_at or 0, b.done_at or 0
		if ta ~= tb then
			return ta > tb
		end
		return a.id < b.id
	end)
	local reviewing = ui_state.reviewing and #due_list > 0

	-- The tab holding the origin pane, first in the right column (design R1).
	local origin_tab: Model.Tab? = nil
	if ui_state.origin ~= nil then
		for _, t in win.tabs do
			for _, r in t.rows do
				if r.pane == ui_state.origin then
					origin_tab = t
				end
			end
		end
	end
	-- A selected closed tab keeps itself listed, so we can resolve this before we know which
	-- other closed tabs to retain for selected objectives. Never change the stored fold here.
	local done_open = view_state.done_open
	if not done_open and not reviewing and not ui_state.done_folded and tab_picks.primary ~= nil then
		for _, o in done_list do
			for _, tab in o.tabs do
				if Selection.has(tab_picks, tab) and (view_state.scope == "all" or in_session[tab]) then
					done_open = true
					break
				end
			end
			if done_open then
				break
			end
		end
	end
	-- Resolve the primary before grouping tabs or drawing any controls. A folded Done group and
	-- objectives outside this review list aren't range targets (multi-select-graph-nodes, D3).
	local picked: { [string]: Store.Objective } = {}
	if objective_picks.primary ~= nil then
		local function collect(list: { Store.Objective })
			for _, o in list do
				if Selection.has(objective_picks, o.id) then
					picked[o.id] = o
				end
			end
		end
		collect(if reviewing then due_list else open_list)
		if not reviewing and done_open then
			collect(done_list)
		end
	end
	Selection.begin(objective_picks, picked)
	local selected = objective_picks.primary
	local sel_obj = if selected ~= nil then picked[selected] else nil

	-- The origin's session comes first, and its tab first inside it (design R1).
	local picked_tabs: { [number]: boolean } = {}
	local placed: { { s: Model.Session, tabs: { Model.Tab } } } = {}
	for _, s in win.sessions do
		if view_state.scope == "all" or s.id == win.current then
			local tabs: { Model.Tab } = {}
			if origin_tab ~= nil and s.id == origin_tab.session then
				table.insert(tabs, origin_tab)
			end
			for _, t in s.tabs do
				if Selection.has(tab_picks, t.id) then
					picked_tabs[t.id] = true
				end
				if t ~= origin_tab then
					table.insert(tabs, t)
				end
			end
			local entry = { s = s, tabs = tabs }
			if origin_tab ~= nil and s.id == origin_tab.session then
				table.insert(placed, 1, entry)
			else
				table.insert(placed, entry)
			end
		end
	end
	-- Closed tabs linked only by done objectives stay for any selected objective, every review
	-- objective, or a selection of the tab itself.
	local kept_closed: { [number]: boolean } = {}
	for _, o in if reviewing then due_list else picked do
		for _, tab in o.tabs do
			kept_closed[tab] = true
		end
	end
	local closed: { number } = {}
	local elsewhere: { number } = {}
	for tab, st in status_of do
		if st == "closed" and (view_state.scope == "all" or in_session[tab]) and (linked_open[tab] or kept_closed[tab] or Selection.has(tab_picks, tab)) then
			table.insert(closed, tab)
		elseif st == "elsewhere" and view_state.scope == "all" then
			table.insert(elsewhere, tab)
		else
			continue
		end
		if Selection.has(tab_picks, tab) then
			picked_tabs[tab] = true
		end
	end
	local function by_place(a: number, b: number): boolean
		local sa, sb = state.tabs[tostring(a)], state.tabs[tostring(b)]
		local ka = if sa ~= nil then sa.session_name .. string.format("%04d", sa.position) else ""
		local kb = if sb ~= nil then sb.session_name .. string.format("%04d", sb.position) else ""
		if ka ~= kb then
			return ka < kb
		end
		return a < b
	end
	table.sort(closed, by_place)
	table.sort(elsewhere, by_place)
	Selection.begin(tab_picks, picked_tabs)
	local sel_tab = tab_picks.primary
	-- Origin highlighting gives way to either selection and never includes done objectives.
	local origin_focus = if selected == nil and sel_tab == nil and not reviewing and origin_tab ~= nil
			and (view_state.scope == "all" or origin_tab.session == win.current)
		then origin_tab.id else nil
	-- The tab the nodes' link buttons toggle: the primary tab, else the
	-- origin's tab while the right column shows it, whatever is selected (quick-link-button, design
	-- D1). None while an objective is lifted, since the drop zones cover the nodes (D2). A closed or
	-- other-window tab's label comes from its snapshot, as its node's does.
	local quick_tab: { id: number, label: string }? = nil
	if ui_state.moving == nil then
		if sel_tab ~= nil then
			local t = win.tabs[sel_tab]
			quick_tab = { id = sel_tab, label = if t ~= nil then t.label else ghost(sel_tab, state.tabs[tostring(sel_tab)], "closed").label }
		elseif origin_tab ~= nil and (view_state.scope == "all" or origin_tab.session == win.current) then
			quick_tab = { id = origin_tab.id, label = origin_tab.label }
		end
	end

	-- Left column.
	local left = Layout.stack()
	local left_kids: { Node } = {}
	local obj_cy: { [string]: number } = {}
	-- Attention (attention-marks-and-titles D3; search-and-tab-marks D6): each live tab's mark, worked
	-- out once: the strongest agent call over its rows, ranked by RANK (working-mark D2), and the titles
	-- of the rows making it. Closed and elsewhere tabs have no live rows, so they never mark.
	local tab_marks: { [number]: Mark } = {}
	local tab_seen: { [number]: boolean } = {}
	local function tab_mark(tab: number): Mark?
		if tab_seen[tab] then
			return tab_marks[tab]
		end
		tab_seen[tab] = true
		local kind = ""
		local names: { string } = {}
		local t = win.tabs[tab]
		if t ~= nil then
			for _, row in t.rows do
				local call = ui_state.attention(row) or ""
				local rank = RANK[call] or 0
				if rank > (RANK[kind] or 0) then
					kind, names = call, { row.title }
				elseif rank > 0 and call == kind and table.find(names, row.title) == nil then
					table.insert(names, row.title)
				end
			end
		end
		if kind == "" then
			return nil
		end
		local mark = { kind = kind, names = names }
		tab_marks[tab] = mark
		return mark
	end
	-- An objective's mark: the strongest over its live tabs, naming the tabs that make it.
	local function mark_of(o: Store.Objective): Mark?
		local kind = ""
		local names: { string } = {}
		for _, tab in o.tabs do
			local m = tab_mark(tab)
			if m ~= nil then
				local rank = RANK[m.kind] or 0
				if rank > (RANK[kind] or 0) then
					kind, names = m.kind, { win.tabs[tab].label }
				elseif m.kind == kind then
					table.insert(names, win.tabs[tab].label)
				end
			end
		end
		return if kind ~= "" then { kind = kind, names = names } else nil
	end
	-- The sort method; by priority, the lifted objective's priority bounds its drop (sort-by-priority, D4).
	local lifted = if ui_state.moving ~= nil then Store.find(state, ui_state.moving) else nil
	local sorting: Sorting = { by = state.settings.sort, lifted = if lifted ~= nil then lifted.priority else nil }
	-- The tabs Close in the question on show would close, marked on their nodes (mark-closing-tabs D1):
	-- the bar's are added in add_node and the header's in add_tab; the notice's here, before both
	-- columns, and the notice reuses its list.
	local closing: { [number]: boolean } = {}
	local notice_tabs: { number }? = nil
	do
		local uc, c = ui_state.undo_close, ui_state.confirm
		local o = if uc ~= nil and c ~= nil and c.kind == "close" and c.where == "notice" and c.id == uc.id then Store.find(state, uc.id) else nil
		if o ~= nil then
			local tabs = M.closable(state, win, o)
			if #tabs > 0 then
				notice_tabs = tabs
				for _, tab in tabs do
					closing[tab] = true
				end
			end
		end
	end
	-- One objective node; its title lines set its height (attention-marks-and-titles D1).
	local function add_node(o: Store.Objective, review: boolean?)
		table.insert(objective_picks.order, o.id)
		local first = Layout.first(left)
		local title = Text.wrap(o.title, Layout.title.width, Layout.title.lines)
		local acts: Acts? = nil
		if o.id == selected then
			local tabs, kept = {}, 0
			if o.done then
				tabs, kept = M.closable(state, win, o)
			end
			local c = ui_state.confirm
			local ask: string? = nil
			if c ~= nil and c.kind == "close" and c.where == "bar" and c.id == o.id and #tabs > 0 then
				ask = "close"
				for _, tab in tabs do
					closing[tab] = true
				end
			elseif c ~= nil and c.kind == "reopen" and c.id == o.id and o.done then
				ask = "reopen"
			end
			acts = { close = #tabs, kept = kept, ask = ask, names = if ask == "close" then quote_list(tab_labels(win, tabs)) else nil }
		end
		obj_cy[o.id] = Layout.add_obj(left, review, #title, acts ~= nil, acts ~= nil and acts.ask ~= nil)
		local lit = false
		if not picked[o.id] and (sel_tab ~= nil or (origin_focus ~= nil and not o.done)) then
			for _, tab in o.tabs do
				if picked_tabs[tab] or tab == origin_focus then
					lit = true
					break
				end
			end
		end
		local qlink: QLink? = nil
		if quick_tab ~= nil then
			qlink = { tab = quick_tab.id, label = quick_tab.label, on = table.find(o.tabs, quick_tab.id) ~= nil }
		end
		table.insert(left_kids, objective_node(o, ui_state, first, title, mark_of(o), review, acts, lit, sorting, qlink))
	end
	if reviewing then
		for _, o in due_list do
			add_node(o, true)
		end
	elseif #state.objectives == 0 then
		local first = Layout.first(left)
		Layout.add_hint(left)
		table.insert(left_kids, el("div", { class = "ob-hint" .. first, key = "hint" }, {
			span("ob-line", "No objectives yet.", { key = "a" }),
			span("ob-line ob-dim", "Click ＋ New objective above to add one.", { key = "b" }),
		}))
	elseif #open_list == 0 and #done_list == 0 then
		local first = Layout.first(left)
		Layout.add_hint(left)
		table.insert(left_kids, el("div", { class = "ob-hint" .. first, key = "hint" }, {
			span("ob-line", "No objectives match this filter.", { key = "a" }),
		}))
	end
	for _, o in (if reviewing then {} else open_list) :: { Store.Objective } do
		add_node(o)
	end
	if #done_list > 0 and not reviewing then
		local first = Layout.first(left)
		Layout.add_group(left)
		local row: { Node } = {
			span("ob-caret", if done_open then "▾" else "▸", { key = "caret" }),
			span("ob-gtext", string.format("Done (%d)", #done_list), { key = "text" }),
		}
		-- While open, the row ends in the Done group's sort button (done-sort-button, design D3); its
		-- click runs instead of the row's.
		if done_open then
			local dsort = DSORTS[state.settings.done_sort] or DSORTS.priority
			table.insert(row, el("span", { class = "ob-btn ob-btn-quiet ob-sortbtn ob-dsortbtn", key = "sort", title = dsort.tip, actions = { click = "setdsort=" .. dsort.next } }, {
				{ k = "icon", p = { name = "swap" } } :: any,
				span("ob-sortt", dsort.label, { key = "t" }),
			}))
		end
		local toggle = if done_open then "donegrp=fold" else "donegrp=open"
		table.insert(left_kids, el("div", { class = "ob-group ob-donegrp" .. first, key = "donegrp", actions = { click = toggle } }, row))
		if done_open then
			for _, o in done_list do
				add_node(o)
			end
		end
	end

	-- Right column.
	local right = Layout.stack()
	local right_kids: { Node } = {}
	local tab_cy: { [number]: number } = {}
	local sel_tabs: { [number]: boolean } = {}
	if sel_obj ~= nil then
		for _, tab in sel_obj.tabs do
			sel_tabs[tab] = true
		end
	end
	-- Open or done, the selected objective's links change through these bars
	-- (custom-order-and-direct-controls, design D10).
	local function link_of(tab: number): Link?
		if sel_obj == nil then
			return nil
		end
		return { unlink = sel_tabs[tab] == true, title = sel_obj.title }
	end
	-- The tab menu's rows: every open objective in the graph's order, whatever the filters (design P6;
	-- sort-by-priority D2; pin-new-objective D3).
	local menu_objs = Store.open_in_order(state, ui_state.held, ui_state.pinned)
	-- Each row's label carries the creation time; a menu row's `detail` is only a tooltip
	-- (creation-time-suffix D3). Formatted once, not once per tab.
	local menu_labels: { [string]: string } = {}
	for _, o in menu_objs do
		local created = Dates.short(o.created)
		menu_labels[o.id] = if created ~= nil then o.title .. " · " .. created else o.title
	end
	local function menu_of(tab: number): { any }
		if #menu_objs == 0 then
			return { { id = "none", label = "No objectives yet", disabled = "Create one with ＋ New objective" } }
		end
		local rows: { any } = { { header = "Link to" } }
		for _, o in menu_objs do
			table.insert(rows, { id = "lnk=" .. o.id .. ":" .. tab, label = menu_labels[o.id], checked = table.find(o.tabs, tab) ~= nil })
		end
		return rows
	end
	local done_tabs: { number } = {}
	local done_labels: { string } = {}
	local function add_tab(t: Model.Tab, status: string)
		table.insert(tab_picks.order, t.id)
		local first = Layout.first(right)
		local link = link_of(t.id)
		local resume = false
		if status == "closed" then
			for _, r in t.rows do
				-- Only a row stored as an agent: a chat saved under a pane id another pane now holds
				-- must not turn a shell into a chat. Its file must still be there (design D4).
				local s = if r.kind == "agent" then state.agents[tostring(r.pane)] else nil
				if s ~= nil and tern.fs.exists(s.session) then
					resume = true
				end
			end
		end
		-- The trash icon's question, for a live tab only (close-tab-from-node, D3).
		local c = ui_state.confirm
		local asking = status == "live" and c ~= nil and c.kind == "tab" and c.id == tostring(t.id)
		local linked = linked_open[t.id] == true or linked_done[t.id] == true
		local mark = if status == "live" then tab_mark(t.id) else nil
		-- A live tab only done objectives link joins "Close n done tabs" (D11).
		local done_only = status == "live" and linked_done[t.id] == true and not linked_open[t.id]
		local closes = status == "live" and closing[t.id] == true
		local node, details = tab_node(t, status, first, linked_open[t.id] == true, link, menu_of(t.id), ui_state, view_state.expanded, resume, linked, asking, mark, closes)
		-- The foot row: "Go to tab" on every live tab, and the link bar while an objective is selected.
		tab_cy[t.id] = Layout.add_tab(right, #t.rows, details, status == "live" or link ~= nil)
		table.insert(right_kids, node)
		if done_only then
			table.insert(done_tabs, t.id)
			table.insert(done_labels, t.label)
		end
	end
	local function ghost_group(title: string, key: string, list: { number }, status: string)
		if #list == 0 then
			return
		end
		local first = Layout.first(right)
		Layout.add_group(right)
		table.insert(right_kids, el("div", { class = "ob-group" .. first, key = key }, {
			span("ob-gtext", title, { key = "text" }),
		}))
		for _, tab in list do
			add_tab(ghost(tab, state.tabs[tostring(tab)], status), status)
		end
	end
	-- Draws the column in the order above, for the tabs `keep` accepts (all without it). `prefix` keeps
	-- the keys of headings that show in both sections apart (design D4).
	local function place(keep: ((tab: number) -> boolean)?, prefix: string)
		local function kept(list: { number }): { number }
			if keep == nil then
				return list
			end
			local out: { number } = {}
			for _, tab in list do
				if keep(tab) then
					table.insert(out, tab)
				end
			end
			return out
		end
		for _, p in placed do
			local tabs = p.tabs
			if keep ~= nil then
				tabs = {}
				for _, t in p.tabs do
					if keep(t.id) then
						table.insert(tabs, t)
					end
				end
			end
			if keep == nil or #tabs > 0 then
				local s = p.s
				local first = Layout.first(right)
				Layout.add_session(right)
				table.insert(right_kids, el("div", { class = "ob-session" .. first .. (if s.current then " ob-session-current" else ""), key = prefix .. "s:" .. s.id }, {
					span("ob-sname", s.name, { key = "name" }),
					if s.current then span("ob-scur", "● current", { key = "cur" }) else nil :: any,
				}))
				for _, t in tabs do
					add_tab(t, "live")
				end
			end
		end
		ghost_group("Closed tabs", prefix .. "closedgrp", kept(closed), "closed")
		ghost_group("Other windows", prefix .. "elsegrp", kept(elsewhere), "elsewhere")
	end
	-- While a close question shows, the shown tabs its Close would close come first under "Closes"
	-- (mark-closing-tabs D7). The header's are gathered here, before any tab is drawn (D1).
	if ui_state.confirm ~= nil and ui_state.confirm.kind == "done_tabs" then
		for _, p in placed do
			for _, t in p.tabs do
				if linked_done[t.id] and not linked_open[t.id] then
					closing[t.id] = true
				end
			end
		end
	end
	local function closes(tab: number): boolean
		return closing[tab] == true
	end
	local n_close = 0
	for _, p in placed do
		for _, t in p.tabs do
			if closes(t.id) then
				n_close += 1
			end
		end
	end
	if n_close > 0 then
		local first = Layout.first(right)
		Layout.add_group(right)
		table.insert(right_kids, el("div", { class = "ob-group ob-closehead" .. first, key = "closehead", title = "These tabs close if you click Close" }, {
			span("ob-gtext", "Closes", { key = "text" }),
		}))
		place(closes, "c")
	end
	-- While an objective is selected, the shown tabs it links now come first under a heading, and a
	-- divider leads to the rest; a link change moves its tab on the next render (linked-section D1).
	-- Closing tabs are in neither part (mark-closing-tabs D7).
	local n_top, n_rest = 0, 0
	local function count(tab: number)
		if closes(tab) then
			return
		end
		if sel_obj ~= nil and sel_tabs[tab] == true then
			n_top += 1
		else
			n_rest += 1
		end
	end
	for _, p in placed do
		for _, t in p.tabs do
			count(t.id)
		end
	end
	for _, tab in closed do
		count(tab)
	end
	for _, tab in elsewhere do
		count(tab)
	end
	local function divider()
		Layout.add_divider(right)
		table.insert(right_kids, el("div", { class = "ob-divider", key = "divider" }, {
			el("div", { class = "ob-drule", key = "a" }),
			span("ob-dpill", "Other tabs", { key = "text" }),
			el("div", { class = "ob-drule", key = "b" }),
		}))
	end
	if sel_obj ~= nil and n_top > 0 then
		local heading = "Linked to “" .. sel_obj.title .. "”"
		local first = Layout.first(right)
		Layout.add_group(right)
		table.insert(right_kids, el("div", { class = "ob-group ob-linkhead" .. first, key = "linkhead", title = heading }, {
			span("ob-gtext", heading, { key = "text" }),
		}))
		place(function(tab)
			return sel_tabs[tab] == true and not closes(tab)
		end, "l")
		if n_rest > 0 then
			divider()
			place(function(tab)
				return sel_tabs[tab] ~= true and not closes(tab)
			end, "")
		end
	elseif n_close > 0 then
		-- Everything after "Closes", with no linked section left to head it.
		if n_rest > 0 then
			divider()
			place(function(tab)
				return not closes(tab)
			end, "")
		end
	else
		place(nil, "")
	end

	-- Visit each link once, even when both ends are selected. Done objectives only contribute
	-- highlighted links, including in review mode (multi-select-graph-nodes, D5).
	local edges: { Edges.Edge } = {}
	local function add_edges(o: Store.Objective)
		local from = obj_cy[o.id]
		local chosen = picked[o.id] ~= nil
		for _, tab in o.tabs do
			local to = tab_cy[tab]
			local strong = chosen or picked_tabs[tab] == true or (not o.done and tab == origin_focus)
			if to ~= nil and (not o.done or strong) then
				table.insert(edges, {
					from = from,
					to = to,
					priority = o.priority,
					done = o.done,
					dashed = status_of[tab] ~= "live" or (o.done and picked_tabs[tab] == true),
					strong = strong,
				})
			end
		end
	end
	if not reviewing then
		for _, o in open_list do
			add_edges(o)
		end
	end
	if sel_tab ~= nil or selected ~= nil then
		for _, o in if reviewing then due_list else done_list do
			if obj_cy[o.id] ~= nil and (picked[o.id] or sel_tab ~= nil) then
				add_edges(o)
			end
		end
	end
	local height = math.max(left.y, right.y)
	local css, layers = Edges.build(edges, height)
	local gap_kids: { Node } = {}
	for i, cls in layers do
		table.insert(gap_kids, el("div", { class = cls, key = "e" .. i }))
	end

	-- Header: scope, tag filter, notices, review, new.
	local head: { Node } = {
		el("div", { class = "ob-seg", key = "scope" }, {
			span("ob-segb" .. (if view_state.scope == "all" then " ob-on" else ""), "All", { key = "all", actions = { click = "scope=all" } }),
			span("ob-segb" .. (if view_state.scope == "session" then " ob-on" else ""), "This session", {
				key = "session",
				actions = { click = "scope=session" },
			}),
		}),
	}
	-- The search (search-and-tab-marks, design D4): its button, or the chip showing it, whose text
	-- opens the field again and whose × ends it.
	if ui_state.search ~= nil then
		table.insert(head, el("div", { class = "ob-searchchip", key = "search" }, {
			el("span", { class = "ob-sq", key = "q", title = "Search: “" .. ui_state.search .. "” · click to change", actions = { click = "search=" } }, {
				{ k = "icon", p = { name = "search" } } :: any,
				span("ob-sqt", ui_state.search, { key = "t" }),
			}),
			el("span", { class = "ob-sx", key = "x", title = "End the search", actions = { click = "unsearch=" } }, {
				{ k = "icon", p = { name = "x" } } :: any,
			}),
		}))
	else
		table.insert(head, el("span", { class = "ob-btn ob-btn-quiet ob-searchbtn", key = "search", title = "Search titles, notes and tags", actions = { click = "search=" } }, {
			{ k = "icon", p = { name = "search" } } :: any,
		}))
	end
	-- The sort button (sort-button, design D3): the method's name; a click sorts by the next method.
	local sort = SORTS[state.settings.sort] or SORTS.priority
	table.insert(head, el("span", { class = "ob-btn ob-btn-quiet ob-sortbtn", key = "sort", title = sort.tip, actions = { click = "setsort=" .. sort.next } }, {
		{ k = "icon", p = { name = "swap" } } :: any,
		span("ob-sortt", sort.label, { key = "t" }),
	}))
	local tags: { Node } = {}
	for _, tag in Store.all_tags(state) do
		table.insert(tags, span("ob-chip ob-ftag" .. (if view_state.tag == tag then " ob-on" else ""), "#" .. tag, {
			key = tag,
			title = if view_state.tag == tag then "Show every tag" else "Show only #" .. tag,
			actions = { click = "tag=" .. tag },
		}))
	end
	table.insert(head, el("div", { class = "ob-ftags", key = "tags" }, tags))
	table.insert(head, el("div", { class = "ob-spacer", key = "sp" }))
	if lifted ~= nil then
		-- While a node is lifted (design D2); the lifting click already dropped any Undo notice.
		local text = "Moving “" .. lifted.title .. "”"
		table.insert(head, el("div", { class = "ob-undo ob-moving", key = "moving" }, {
			span("ob-undo-text", text .. " ·", { key = "text", title = text .. ": click above or below another objective" }),
			span("ob-undo-btn", "Cancel", { key = "btn", actions = { click = "unlift=" } }),
		}))
	end
	if ui_state.undo ~= nil then
		-- After marking done or removing (review design D6); any other click in the graph drops it.
		local kids: { Node } = {
			span("ob-undo-text", ui_state.undo .. " ·", { key = "text", title = ui_state.undo }),
			span("ob-undo-btn", "Undo", { key = "btn", actions = { click = "undo=" } }),
		}
		local close = ui_state.undo_close
		local target = if close ~= nil then Store.find(state, close.id) else nil
		local n = if notice_tabs ~= nil then #notice_tabs elseif target ~= nil then #(M.closable(state, win, target)) else 0
		if notice_tabs ~= nil and target ~= nil then
			-- The notice's "Close n tabs" asks in place (D4); Cancel brings the notice back as it was. Its
			-- tooltip names the tabs (mark-closing-tabs D5).
			kids = {
				span("ob-undo-text", "Close " .. plural(n, "tab") .. " of “" .. target.title .. "”? ·", {
					key = "text",
					title = "Close " .. quote_list(tab_labels(win, notice_tabs)) .. "? Closing ends their programs; saved chats come back with Resume.",
				}),
				span("ob-undo-btn ob-undo-close", "Close", { key = "cfm", actions = { click = "cfm=" } }),
				span("ob-undo-sep", "·", { key = "sep" }),
				span("ob-undo-btn", "Cancel", { key = "cfx", actions = { click = "cfx=" } }),
			}
		elseif close ~= nil and n > 0 then
			-- After marking done, the tabs "Close n tabs" would close (close-linked-tabs D8).
			table.insert(kids, span("ob-undo-sep", "·", { key = "sep" }))
			table.insert(kids, span("ob-undo-btn ob-undo-close", "Close " .. plural(n, "tab"), {
				key = "close",
				title = "Close this objective's tabs; asks first",
				actions = { click = "closetabs=" .. close.id },
			}))
		end
		table.insert(head, el("div", { class = "ob-undo", key = "undo" }, kids))
	end
	if #done_tabs > 0 then
		-- The live tabs shown that only done objectives link (D11); it asks in place first (D4).
		local what = plural(#done_tabs, "done tab")
		local c = ui_state.confirm
		if c ~= nil and c.kind == "done_tabs" then
			table.insert(head, el("div", { class = "ob-undo ob-ask-head", key = "closedone" }, {
				span("ob-undo-text", "Close " .. what .. "? ·", {
					key = "text",
					title = "Close " .. quote_list(done_labels) .. "? Closing ends their programs; saved chats come back with Resume. No link changes.",
				}),
				span("ob-undo-btn ob-undo-close", "Close", { key = "cfm", actions = { click = "cfm=" } }),
				span("ob-undo-sep", "·", { key = "sep" }),
				span("ob-undo-btn", "Cancel", { key = "cfx", actions = { click = "cfx=" } }),
			}))
		else
			table.insert(head, span("ob-btn ob-btn-quiet ob-closedone", "Close " .. what, {
				key = "closedone",
				title = "Close the " .. what .. ", which only done objectives link; asks first",
				actions = { click = "closedone=" },
			}))
		end
	end
	if #due_list > 0 then
		table.insert(head, span("ob-btn ob-btn-quiet ob-revbtn" .. (if reviewing then " ob-on" else ""), string.format("Review (%d)", #due_list), {
			key = "review",
			title = if reviewing then "Back to all objectives" else "Review the done objectives that are due",
			actions = { click = "rev=" },
		}))
	end
	-- Configure's settings page (custom-order-and-direct-controls, design D6).
	table.insert(head, el("span", { class = "ob-btn ob-btn-quiet ob-gear", key = "gear", title = "Configure", actions = { click = "page=settings" } }, {
		{ k = "icon", p = { name = "gear" } } :: any,
	}))
	table.insert(head, span("ob-btn ob-btn-primary", "＋ New objective", { key = "new", actions = { click = "new=" } }))

	local batch = if next(objective_picks.extra) ~= nil then batch_of(picked) else nil
	local question = ui_state.confirm
	local asking: string? = nil
	local changed = false
	if question ~= nil and question.targets ~= nil then
		local current = if batch == nil then nil elseif question.kind == "batch_remove" then batch.done else batch.open
		if current ~= nil and same_targets(question.targets, current) then
			asking = question.kind
		else
			changed = true
		end
	end
	local kids = { el("div", { class = "ob-head", key = "head" }, head) }
	if batch ~= nil then
		table.insert(kids, batch_bar(batch, asking))
	end
	table.insert(kids, el("div", { class = "ob-graph", key = "graph" }, {
		el("div", { class = "ob-col ob-col-l", key = "l" }, left_kids),
		el("div", { class = "ob-gap", key = "gap" }, gap_kids),
		el("div", { class = "ob-col ob-col-r", key = "r" }, right_kids),
	}))
	local view = el("div", { class = "ob-root", key = "root", actions = { click = "bg=" } }, kids)
	return { view = view, css = css, closed = closed, done_tabs = done_tabs, due = #due_list, batch = batch, batch_changed = changed }
end

-- A segmented choice of the settings page: `options` are {value, label}; `act` takes the value.
local function segments(key: string, current: string, options: { { string } }, act: string): Node
	local kids: { Node } = {}
	for _, o in options do
		table.insert(kids, span("ob-segb" .. (if o[1] == current then " ob-on" else ""), o[2], {
			key = o[1],
			actions = { click = act .. "=" .. o[1] },
		}))
	end
	return el("div", { class = "ob-seg", key = key }, kids)
end

-- `wrap`: the controls may go onto a second line on a narrow graph rather than run past the page
-- (done-sort-button, design D6).
local function setting_row(key: string, label: string, kids: { Node }, wrap: boolean?): Node
	local row: { Node } = { span("ob-slabel", label, { key = "label" }) }
	for _, k in kids do
		table.insert(row, k)
	end
	return el("div", { class = "ob-srow" .. (if wrap then " ob-srow-wrap" else ""), key = key }, row)
end

-- Configure's settings page, drawn in the graph's canvas in place of the columns (design D6): the
-- plugin's shortcuts as Tern's keymap has them (`keys`, by command id; D7), the new-objective
-- defaults (D8) and both sort methods (sort-by-priority D5; sort-button D7; done-sort-button D6). No
-- edges.
function M.build_settings(state: Store.State, keys: { [string]: { string } }): Built
	local rows: { Node } = { el("div", { class = "ob-sh", key = "h", text = "Shortcuts" }) }
	for _, c in Keys.COMMANDS do
		local chords = keys[c.id] or {}
		local shown: { string } = {}
		for _, chord in chords do
			table.insert(shown, Keys.display(chord))
		end
		local at_default = if c.default ~= nil
			then #chords == 1 and Keys.canon(chords[1]) == Keys.canon(c.default :: string)
			else #chords == 0
		local kids: { Node } = {
			span("ob-skeys" .. (if #shown == 0 then " ob-dim" else ""), if #shown > 0 then table.concat(shown, "  ") else "none", { key = "keys" }),
			span("ob-btn ob-btn-quiet ob-sbtn", "Change", { key = "chg", title = "Type a new shortcut", actions = { click = "kchg=" .. c.id } }),
			span("ob-btn ob-btn-quiet ob-sbtn", "Remove", { key = "rm", title = "No shortcut", actions = { click = "krm=" .. c.id } }),
		}
		if not at_default then
			table.insert(kids, span("ob-btn ob-btn-quiet ob-sbtn", "Reset", {
				key = "rst",
				title = if c.default ~= nil then "Back to " .. Keys.display(c.default :: string) else "Back to no shortcut",
				actions = { click = "krst=" .. c.id },
			}))
		end
		table.insert(rows, setting_row("k:" .. c.id, c.label, kids))
	end
	table.insert(rows, span("ob-line ob-dim ob-snote", "Shortcuts are saved in Tern's keybinds, so Settings › Keyboard shows them too.", { key = "note" }))
	local set = state.settings
	local defaults: { Node } = {
		el("div", { class = "ob-sh", key = "h", text = "New objectives" }),
		setting_row("prio", "Start at", {
			segments("seg", tostring(set.start_priority), { { "0", "P0" }, { "1", "P1" }, { "2", "P2" }, { "3", "P3" } }, "setprio"),
		}),
		setting_row("place", "Place", {
			segments("seg", set.new_place, { { "top", "Top" }, { "bottom", "Bottom" } }, "setplace"),
		}),
	}
	local order: { Node } = {
		el("div", { class = "ob-sh", key = "h", text = "Order" }),
		setting_row("sort", "Sort by", {
			segments("seg", set.sort, { { "own", "Your order" }, { "priority", "Priority" }, { "created", "Newest first" } }, "setsort"),
		}),
		setting_row("dsort", "Sort Done by", {
			segments("seg", set.done_sort, { { "recent", "Recently done" }, { "priority", "Priority" }, { "created", "Newest first" }, { "review", "Next review" } }, "setdsort"),
		}, true),
		span("ob-line ob-dim ob-snote", "Priority keeps your order within each priority. The sort buttons in the graph's header and Done group change these too.", { key = "note" }),
	}
	local head: { Node } = {
		span("ob-stitle", "Settings", { key = "title" }),
		el("div", { class = "ob-spacer", key = "sp" }),
		span("ob-btn ob-btn-quiet", "Back to graph", { key = "back", actions = { click = "page=graph" } }),
	}
	local view = el("div", { class = "ob-root ob-settings", key = "root" }, {
		el("div", { class = "ob-head", key = "head" }, head),
		el("div", { class = "ob-ssec", key = "keys" }, rows),
		el("div", { class = "ob-ssec", key = "defaults" }, defaults),
		el("div", { class = "ob-ssec", key = "order" }, order),
	})
	return { view = view, css = "", closed = {}, done_tabs = {}, due = 0 }
end

return M
