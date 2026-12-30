local bc = require "busted-copas"
local FakeBroker4 = require "busted-luamqttt.fake_broker4"
local RealBroker = require "busted-luamqttt.real_broker"
local Recorder = require "busted-luamqttt.recorder"
local connect = require "busted-luamqttt.connect"


describe("homie-p1.homie5", function()

  local Homie5
  local broker


  before_each(function()
    Homie5 = require "homie-p1.homie5"
    broker = FakeBroker4.new()
  end)


  after_each(function()
    broker:stop()
  end)


  -- A `Recorder` wrapping a fresh observer client on the same fake broker,
  -- for specs that subscribe to a device's own topics from "outside" it.
  local function new_recorder(id)
    return Recorder.new(connect(broker, id))
  end



  describe("update()", function()

    local homie5


    before_each(function()
      homie5 = Homie5.new {
        id = "homiep1",
        name = "Test P1 bridge",
        uri = "fake-broker",
        connector = broker:connector(),
        broker_state = 0.05, -- restore not under test here; keep start() fast
      }
      homie5.device:start()
      bc.wait(function() return homie5.device:get_state() == "ready" end)
    end)


    it("warns once, not on every datagram, for a meter type with no matching child device",
       bc.timeout(3, function()
      local rec = new_recorder("observer")
      rec:subscribe("homie/5/homiep1/$log/warn")

      homie5:update({ meter1 = { type = "water" } })
      homie5:update({ meter1 = { type = "water" } })
      homie5:update({ meter1 = { type = "water" } })

      -- Flush anything the three updates above might still have in flight:
      -- wait for a distinct, known-later message on the same topic before
      -- counting, so a wrongly-repeated warning couldn't still be pending.
      homie5.device.logger:warn("barrier")
      rec:wait_for("homie/5/homiep1/$log/warn", "barrier")

      assert.equals(2, rec:count("homie/5/homiep1/$log/warn")) -- the one warning + the barrier
    end))


    it("warns again for a different unmatched meter type", bc.timeout(3, function()
      local rec = new_recorder("observer")
      rec:subscribe("homie/5/homiep1/$log/warn")

      homie5:update({ meter1 = { type = "water" } })
      homie5:update({ meter2 = { type = "thermal" } })

      bc.wait(function() return rec:count("homie/5/homiep1/$log/warn") >= 2 end)
      assert.equals(2, rec:count("homie/5/homiep1/$log/warn"))
    end))


    it("does not warn for a matched meter type (electricity)", bc.timeout(3, function()
      local rec = new_recorder("observer")
      rec:subscribe("homie/5/homiep1/$log/warn")

      homie5:update({ meter1 = { type = "electricity", ["power-in"] = { value = 1.234 } } })

      homie5.device.logger:warn("barrier")
      rec:wait_for("homie/5/homiep1/$log/warn", "barrier")

      assert.equals(1, rec:count("homie/5/homiep1/$log/warn")) -- only the barrier
    end))

  end)



  -- `Device.new`'s `broker_state` is per-device, not inherited by children
  -- (see `Device:add_child`) -- a child builds its own `Device` instance,
  -- with its own `opts`, independent of its parent's.
  it("sets broker_state on the root and both children, so homie-log/1/0's " ..
     "'level' property (the only settable/retained property any of these " ..
     "devices has) can actually be recovered", function()
    local homie5 = Homie5.new {
      id = "homiep1",
      name = "Test P1 bridge",
      uri = "fake-broker",
      connector = broker:connector(),
    }

    assert.is_truthy(homie5.device.broker_state)
    assert.is_truthy(homie5.device.children["electricity-meter"].broker_state)
    assert.is_truthy(homie5.device.children["gas-meter"].broker_state)
  end)

end)



-- Conformance tier: recovering a settable retained property (homie-log/1/0's
-- `level`) from the broker's retained `$target` across a (simulated) restart
-- needs a real broker's retained-message replay-on-subscribe --
-- `FakeBroker4`/`FakeBroker5` deliberately don't implement it (see
-- busted-luamqttt's "fake vs. real broker" docs). Skips gracefully when
-- neither docker nor podman is available.
describe("homie-p1.homie5: state recovery across restarts (real broker)", function()

  local Homie5
  local broker, uri, start_err


  before_each(function()
    Homie5 = require "homie-p1.homie5"
    local info
    broker, info, start_err = RealBroker.start_if_available()
    uri = info and info.uri
  end)


  after_each(function()
    if broker then
      broker:stop()
    end
  end)


  local function skip_if_unavailable()
    local reason = RealBroker.unavailable_reason(broker, start_err)
    if reason then
      pending(reason)
      return true
    end
    return false
  end


  it("recovers a log level set via /set after a simulated restart, " ..
     "using homie-p1.homie5's own default broker_state (not an override)",
     bc.timeout(40, function()
    if skip_if_unavailable() then return end

    -- No `broker_state` passed below, deliberately: this must exercise
    -- `homie-p1.homie5`'s own default (3s, on root + both children,
    -- applied sequentially -- see `Device:_handle_connect_recursive` --
    -- so reaching "ready" can take ~9s), not a test-supplied override that
    -- would pass even if the module itself never set one.
    local homie5_1 = Homie5.new {
      id = "homiep1",
      name = "Test P1 bridge",
      uri = uri,
    }
    homie5_1.device:start()
    bc.wait(function() return homie5_1.device:get_state() == "ready" end, 15)
    assert.equals("info", homie5_1.device:get_log_level()) -- sanity: starts at the default

    local rec = Recorder.new(connect(uri, "observer"))
    rec:subscribe("homie/5/homiep1/log/level/$target", nil, 10)

    local setter = connect(uri, "setter")
    setter:publish{ topic = "homie/5/homiep1/log/level/set", payload = "debug" }
    bc.wait(function() return homie5_1.device:get_log_level() == "debug" end, 10)

    -- The local in-process value above only proves `execute()` ran, not
    -- that the retained `$target` echo (what a restart actually recovers
    -- from) reached the broker yet -- that publish is fire-and-forget, so
    -- wait for it explicitly before stopping, or `stop()` could race it.
    rec:wait_for("homie/5/homiep1/log/level/$target", "debug", 10)
    setter:shutdown()

    homie5_1.device:stop()

    -- A fresh instance, same id, same broker -- simulates the bridge
    -- restarting as a new process, with only the broker's retained state
    -- to recover from. Again, no `broker_state` override.
    local homie5_2 = Homie5.new {
      id = "homiep1",
      name = "Test P1 bridge",
      uri = uri,
    }
    homie5_2.device:start()
    bc.wait(function() return homie5_2.device:get_state() == "ready" end, 15)

    assert.equals("debug", homie5_2.device:get_log_level())
  end))

end)
