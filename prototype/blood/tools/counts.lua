-- mpv's own counts, written to --script-opts=counts=FILE twice a second (tools/daily.py)
local out = mp.get_opt("counts")
local function get(name) return mp.get_property_number(name) or -1 end
local function say()
  local f = io.open(out, "a")
  f:write(string.format("t=%.2f drop=%d dec=%d late=%d hwdec=%s\n", get("time-pos"), get("frame-drop-count"),
    get("decoder-frame-drop-count"), get("vo-delayed-frame-count"), mp.get_property("hwdec-current") or "?"))
  f:close()
end
mp.add_periodic_timer(0.5, say)
