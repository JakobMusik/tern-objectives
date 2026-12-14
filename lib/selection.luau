--!strict
-- One graph column. The primary is both the range start and the single target for actions.
-- `order` holds just the node ids from the last graph, before the next click can re-sort it.

local M = {}

export type Column<T> = { primary: T?, extra: { [T]: boolean }, order: { T } }

function M.new<T>(): Column<T>
	return { primary = nil, extra = {}, order = {} }
end

function M.only<T>(column: Column<T>, id: T?)
	column.primary = id
	table.clear(column.extra)
end

function M.has<T>(column: Column<T>, id: T): boolean
	return column.primary == id or column.extra[id] == true
end

local function promote<T>(column: Column<T>)
	column.primary = nil
	for _, id in column.order do
		if column.extra[id] then
			column.extra[id] = nil
			column.primary = id
			return
		end
	end
end

-- Subtract a successful batch before the redraw can move completed nodes into Done.
function M.discard<T>(column: Column<T>, ids: { [T]: boolean })
	for id in ids do
		column.extra[id] = nil
	end
	local primary = column.primary
	if primary ~= nil and ids[primary] then
		promote(column)
	end
end

function M.click<T>(column: Column<T>, id: T, shift: boolean, meta: boolean)
	local primary = column.primary
	if primary == nil then
		M.only(column, id)
	elseif shift then
		local a, b = table.find(column.order, primary), table.find(column.order, id)
		if a == nil or b == nil then
			return
		end
		table.clear(column.extra)
		local step = if a < b then 1 else -1
		for i = a + step, b, step do
			column.extra[column.order[i]] = true
		end
	elseif meta then
		if id == primary then
			promote(column)
		else
			column.extra[id] = if column.extra[id] then nil else true
		end
	else
		M.only(column, if id == primary and next(column.extra) == nil then nil else id)
	end
end

-- Resolve hidden picks before drawing the controls, then reuse the array for the new display order.
function M.begin<T, V>(column: Column<T>, listed: { [T]: V })
	for id in column.extra do
		if listed[id] == nil then
			column.extra[id] = nil
		end
	end
	local primary = column.primary
	if primary ~= nil and listed[primary] == nil then
		promote(column)
	end
	table.clear(column.order)
end

return M
