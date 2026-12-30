--- P1 smartmeter to Homie bridge.
--
-- This module instantiates a Homie 5 device tree (one root device, plus
-- `electricity`/`gas` child devices) posting data read from a P1 smartmeter
-- port.
--
-- The input will be read from a serial port using `socat` to pass the data to
-- `stdout`. The actual socat command is:
--
--      `while : ; do socat [INPUT_STREAM] stdout 2>/dev/null; done`
--
-- this will dismiss any error output and ensures a restart if something fails.
--
-- The module returns a single function that takes an options table. When called
-- it will construct the device tree, start it, and add the P1 reader to the
-- Copas scheduler (without running the scheduler).
-- @copyright Copyright (c) 2022-2026 Thijs Schreijer
-- @author Thijs Schreijer
-- @license MIT, see `LICENSE`.
-- @usage
-- local copas = require "copas"
-- local hp1 = require "homie-p1"
--
-- hp1 {
--   socat_input_stream = "/dev/ttyUSB0,b115200", -- input stream, see socat docs
--   homie_mqtt_uri = "http://mqtthost:123",      -- format: "mqtt(s)://user:pass@hostname:port"
--   homie_domain = "homie",                      -- default: "homie"
--   homie_device_id = "smartmeter",               -- default: "smartmeter"
--   homie_device_name = "Homie smartmeter",      -- default: "P1 Smartmeter"
-- }
--
-- copas()

local copas = require "copas"
local Homie5 = require "homie-p1.homie5"


-- Endless loop restarting socat. Any error to be dismissed.
local stream_open_command = "while : ; do socat %s stdout 2>/dev/null; done"


return function(opts)
  assert(type(opts.socat_input_stream) == "string", "Expected 'socat_input_stream' to be a string value")
  assert(os.execute("socat -h > /dev/null"), "failed to detect 'socat'")

  local homie5 = Homie5.new {
    uri = opts.homie_mqtt_uri,
    domain = opts.homie_domain or "homie",
    id = opts.homie_device_id or "smartmeter",
    name = opts.homie_device_name or "P1 Smartmeter",
  }
  homie5.device:start()

  require("homie-p1.copas").new {
    log = homie5.device.logger,
    stream_open_command = stream_open_command:format(opts.socat_input_stream),
    handler = function(datagram)
      -- handle in a new thread, so any failures will be logged, but won't
      -- stop future updates (queue workers run unprotected)
      copas.addthread(function()
        homie5:update(datagram)
      end)
    end,
  }
end
