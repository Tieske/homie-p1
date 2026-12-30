--- Homie 5 device-profile mapping and wiring.
--
-- Maps each parsed DSMR field (see `homie-p1.parser`) onto a single-value
-- `homie5-device-profiles` sensor-capability node, and builds/updates the
-- root+child `homie5.lua` device tree from parsed datagrams.
-- @copyright Copyright (c) 2022-2026 Thijs Schreijer
-- @author Thijs Schreijer
-- @license MIT, see `LICENSE.md`.

local Device = require "homie5.device"

local M = {}


local function kw_to_w(v) return v * 1000 end       -- raw kW -> homie-sensor-power's W
local function m3_to_l(v) return v * 1000 end        -- raw m3 -> homie-sensor-volume's L


-- `parser.lua`'s meter type ("electricity"/"gas", also used as `M.fields`'s
-- own `meter_type`) -> this module's child device id. Kept distinct from the
-- parser's own vocabulary so the device id can be renamed independently.
local child_ids = {
  electricity = "electricity-meter",
  gas = "gas-meter",
}


--- Field-mapping table, one entry per DSMR field mapped onto a Homie 5 node.
-- Mirrors `parser.lua`'s own `metrics`-table style. Node-id is 1:1 with
-- `field`. `convert` is applied to the parsed value before it is written to
-- the node's `value` property; omitted where the DSMR unit already matches
-- the capability profile's required unit. `profile` is the
-- `homie5-device-profiles` capability name the node's `value` property
-- implements (see `cap-sensors-numeric.md`); `build_nodes` appends the
-- `/1/0` version all of these currently share.
-- @field[1] M.fields
M.fields = {

  -- electricity: power (homie-sensor-power, unit "W", raw kW x1000)
  { meter_type = "electricity", field = "power-in", node = "power-in", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power-out", node = "power-out", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power", node = "power", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power-in-l1", node = "power-in-l1", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power-in-l2", node = "power-in-l2", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power-in-l3", node = "power-in-l3", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power-out-l1", node = "power-out-l1", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power-out-l2", node = "power-out-l2", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },
  { meter_type = "electricity", field = "power-out-l3", node = "power-out-l3", unit = "W", convert = kw_to_w, profile = "homie-sensor-power" },

  -- electricity: voltage (homie-sensor-volt, unit "V", no conversion)
  { meter_type = "electricity", field = "voltage-l1", node = "voltage-l1", unit = "V", profile = "homie-sensor-volt" },
  { meter_type = "electricity", field = "voltage-l2", node = "voltage-l2", unit = "V", profile = "homie-sensor-volt" },
  { meter_type = "electricity", field = "voltage-l3", node = "voltage-l3", unit = "V", profile = "homie-sensor-volt" },

  -- electricity: current (homie-sensor-current, unit "A", no conversion)
  { meter_type = "electricity", field = "current-l1", node = "current-l1", unit = "A", profile = "homie-sensor-current" },
  { meter_type = "electricity", field = "current-l2", node = "current-l2", unit = "A", profile = "homie-sensor-current" },
  { meter_type = "electricity", field = "current-l3", node = "current-l3", unit = "A", profile = "homie-sensor-current" },

  -- electricity: energy (homie-sensor-energy, unit "kWh", no conversion -- DSMR already reports kWh)
  { meter_type = "electricity", field = "delivered-t1", node = "delivered-t1", unit = "kWh", profile = "homie-sensor-energy" },
  { meter_type = "electricity", field = "delivered-t2", node = "delivered-t2", unit = "kWh", profile = "homie-sensor-energy" },
  { meter_type = "electricity", field = "delivered", node = "delivered", unit = "kWh", profile = "homie-sensor-energy" },
  { meter_type = "electricity", field = "returned-t1", node = "returned-t1", unit = "kWh", profile = "homie-sensor-energy" },
  { meter_type = "electricity", field = "returned-t2", node = "returned-t2", unit = "kWh", profile = "homie-sensor-energy" },
  { meter_type = "electricity", field = "returned", node = "returned", unit = "kWh", profile = "homie-sensor-energy" },

  -- electricity: event counters (homie-sensor-count, unit "#", whole-number step)
  { meter_type = "electricity", field = "failures-total", node = "failures-total", unit = "#", format = "::1", profile = "homie-sensor-count" },
  { meter_type = "electricity", field = "failures-long-total", node = "failures-long-total", unit = "#", format = "::1", profile = "homie-sensor-count" },
  { meter_type = "electricity", field = "voltage-sags-l1", node = "voltage-sags-l1", unit = "#", format = "::1", profile = "homie-sensor-count" },
  { meter_type = "electricity", field = "voltage-sags-l2", node = "voltage-sags-l2", unit = "#", format = "::1", profile = "homie-sensor-count" },
  { meter_type = "electricity", field = "voltage-sags-l3", node = "voltage-sags-l3", unit = "#", format = "::1", profile = "homie-sensor-count" },
  { meter_type = "electricity", field = "voltage-swells-l1", node = "voltage-swells-l1", unit = "#", format = "::1", profile = "homie-sensor-count" },
  { meter_type = "electricity", field = "voltage-swells-l2", node = "voltage-swells-l2", unit = "#", format = "::1", profile = "homie-sensor-count" },
  { meter_type = "electricity", field = "voltage-swells-l3", node = "voltage-swells-l3", unit = "#", format = "::1", profile = "homie-sensor-count" },

  -- gas: volume (homie-sensor-volume, unit "L", raw m3 x1000)
  { meter_type = "gas", field = "delivered-total", node = "delivered-total", unit = "L", convert = m3_to_l, profile = "homie-sensor-volume" },
}


-- "power-in-l1" -> "Power in l1", for a readable node `name`.
local function prettify(node_id)
  return node_id:sub(1, 1):upper() .. node_id:sub(2):gsub("%-", " ")
end


-- Builds the `nodes` table (one per mapping-table entry) for one meter type,
-- each node with a single `value` property per `cap-sensors-numeric.md`,
-- advertised under its own `$profile`.
local function build_nodes(meter_type)
  local nodes = {}
  for _, entry in ipairs(M.fields) do
    if entry.meter_type == meter_type then
      nodes[entry.node] = {
        name = prettify(entry.node),
        profile = { entry.profile .. "/1/0" },
        properties = {
          value = {
            name = "Value",
            settable = false,
            retained = true,
            datatype = "float",
            unit = entry.unit,
            format = entry.format,
            -- no `default`: stays unpublished until the first parsed telegram
            -- sets a real value, so a timeseries logger never sees a bogus
            -- datapoint (e.g. "0") appear on every restart
          },
        },
      }
    end
  end
  return nodes
end


--- Builds the root+child device tree and returns a wrapper exposing it.
-- Does not call `device:start()`, that remains the caller's responsibility.
-- @tparam table opts passed through to `Device.new` for the root device
-- (`uri`, `domain`, `id`, `name`, ...); mutated in place to add `homie` and
-- `children`.
-- @tparam[opt=3] number opts.broker_state seconds to wait for the broker's
-- retained `$target` on start, so the homie-log/1/0 `level` property (the
-- only settable/retained property any of these devices has) can actually be
-- recovered across restarts -- `broker_state` is per-device, not inherited
-- by children (see `Device:add_child`), so the same value is applied to the
-- root and both children below. Override (eg. to a small number) only to
-- speed up tests that exercise `start()`; production code should leave this
-- at its default.
-- @treturn table wrapper with fields `device` and method `update`
function M.new(opts)
  opts.homie = "5.0"
  opts.nodes = opts.nodes or {} -- root device is bridge-only, no properties of its own
  local broker_state = opts.broker_state
  if broker_state == nil then
    broker_state = 3
  end
  opts.broker_state = broker_state
  opts.children = {
    [child_ids.electricity] = {
      name = "Electricity Meter", homie = "5.0", profile = { "homie-sensor/1/0" },
      broker_state = broker_state,
      nodes = build_nodes("electricity"),
    },
    [child_ids.gas] = {
      name = "Gas Meter", homie = "5.0", profile = { "homie-sensor/1/0" },
      broker_state = broker_state,
      nodes = build_nodes("gas"),
    },
  }

  local self = {
    device = Device.new(opts),
    _warned_meter_types = {}, -- meter_data.type -> true, once logged, never again
  }

  --- Pushes one parsed datagram's values into the device tree.
  -- @tparam table datagram as returned by `homie-p1.parser`'s `push_line`
  function self:update(datagram)
    for _, meter_data in pairs(datagram) do
      local child = self.device.children[child_ids[meter_data.type]]
      if child then
        for _, entry in ipairs(M.fields) do
          if entry.meter_type == meter_data.type then
            local data = meter_data[entry.field]
            if data then
              local value = data.value
              if entry.convert then
                value = entry.convert(value)
              end
              child.nodes[entry.node].properties.value:set(value)
            end
          end
        end

      elseif not self._warned_meter_types[meter_data.type] then
        -- unsupported meter type (eg. water/thermal): no child device was
        -- built for it, so there's nowhere to write its values. Warn once
        -- per type, not every datagram, since a real telegram repeats this
        -- every few seconds.
        self._warned_meter_types[meter_data.type] = true
        self.device.logger:warn(
          "[homie-p1] datagram has a '%s' meter, but no matching child device was built -- ignoring it",
          meter_data.type)
      end
    end
  end

  return self
end


return M
