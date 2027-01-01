--!strict
-- 아주 작은 신호 도구. 모듈끼리 "이 일이 일어났다"를 알릴 때 쓴다.

export type Connection = {
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local handlers: { (T...) -> () } = {}

	local signal = {}

	function signal.Connect(_self: any, handler: (T...) -> ()): Connection
		table.insert(handlers, handler)
		local connection = {}
		function connection.Disconnect(_conn: any)
			local index = table.find(handlers, handler)
			if index then
				table.remove(handlers, index)
			end
		end
		return connection
	end

	function signal.Fire(_self: any, ...: T...)
		-- 부르는 도중에 연결이 끊겨도 안전하도록 복사본을 돈다.
		for _, handler in table.clone(handlers) do
			task.spawn(handler, ...)
		end
	end

	return signal
end

return Signal
