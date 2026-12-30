local bc = require "busted-copas"
local FakeBroker4 = require "busted-luamqttt.fake_broker4"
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

end)
