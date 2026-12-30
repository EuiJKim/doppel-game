--!strict
-- 작은 신호(이벤트). 엔진의 BindableEvent 를 쓰지 않으므로 어디서나 돌아간다.
-- 듣는 함수는 Fire 한 그 자리에서 바로 불린다. 듣는 함수가 오류를 내면 Fire 한 쪽으로 올라간다.

local Signal = {}
Signal.__index = Signal

export type Connection = { Connected: boolean, Disconnect: (Connection) -> () }

function Signal.new()
	return setmetatable({ _handlers = {} :: { any } }, Signal)
end

function Signal:Connect(fn: (...any) -> ()): Connection
	local handlers = self._handlers
	local conn = { Connected = true } :: any
	local entry = { fn = fn, conn = conn }
	table.insert(handlers, entry)
	function conn.Disconnect(c: any)
		if not c.Connected then
			return
		end
		c.Connected = false
		local i = table.find(handlers, entry)
		if i then
			table.remove(handlers, i)
		end
	end
	return conn
end

function Signal:Once(fn: (...any) -> ()): Connection
	local conn: Connection
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Fire(...: any)
	local handlers = self._handlers
	if #handlers == 0 then
		return
	end
	for _, entry in table.clone(handlers) do
		if entry.conn.Connected then
			entry.fn(...)
		end
	end
end

function Signal:DisconnectAll()
	for _, entry in self._handlers do
		entry.conn.Connected = false
	end
	table.clear(self._handlers)
end

return Signal
