describe("homie-p1", function()


  it("loads the module", function()
    local mymod

    assert.has.no.error(function()
      mymod = require "homie-p1"
    end)

    assert.is["function"](mymod)
  end)

end)
