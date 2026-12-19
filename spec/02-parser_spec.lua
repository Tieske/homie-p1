describe("homie-p1.parser", function()

  local Parser


  before_each(function()
    Parser = require "homie-p1.parser"
  end)


  -- Splits a DSMR test-data file (telegrams separated by their trailing
  -- "!CRC" lines) into one array of lines per telegram.
  local function read_telegrams(path)
    local telegrams = {}
    local lines = {}
    for line in io.lines(path) do
      lines[#lines + 1] = line
      if line:sub(1, 1) == "!" then
        telegrams[#telegrams + 1] = lines
        lines = {}
      end
    end
    return telegrams
  end


  -- Feeds every line of one telegram into a parser instance, returning the
  -- final (complete) datagram.
  local function parse_telegram(parser, lines)
    local datagram
    for _, line in ipairs(lines) do
      local d = parser:push_line(line)
      if d then
        datagram = d
      end
    end
    return datagram
  end



  describe("push_line()", function()

    local telegrams


    before_each(function()
      telegrams = read_telegrams("spec/fixtures/testdata.txt")
    end)



    it("returns 'incomplete' for every line until the datagram's CRC line", function()
      local parser = Parser.new()
      local lines = telegrams[1]

      for i = 1, #lines - 1 do
        local datagram, err = parser:push_line(lines[i])
        assert.is_nil(datagram)
        assert.equals("incomplete", err)
      end

      local datagram = parser:push_line(lines[#lines])
      assert.is.table(datagram)
    end)



    it("keys the returned datagram by equipment-identifier", function()
      local parser = Parser.new()
      local datagram = parse_telegram(parser, telegrams[1])

      assert.is.table(datagram["E0000000000000001"])
      assert.is.table(datagram["G0000000000000002"])
    end)



    it("parses the electricity entry's scalar fields with value and unit", function()
      local parser = Parser.new()
      local datagram = parse_telegram(parser, telegrams[1])
      local electricity = datagram["E0000000000000001"]

      assert.equals("electricity", electricity.type)
      assert.same({ description = "Meter reading electricity received (Tariff 1)", unit = "kWh", value = 22295.233 },
                  electricity["delivered-t1"])
      assert.same({ description = "Meter reading electricity received (Tariff 2)", unit = "kWh", value = 23130.390 },
                  electricity["delivered-t2"])
      assert.same({ description = "Instantaneous electricity power received", unit = "kW", value = 0.000 },
                  electricity["power-in"])
      assert.same({ description = "Instantaneous electricity power returned", unit = "kW", value = 1.226 },
                  electricity["power-out"])
      assert.same({ description = "Instantaneous current L1", unit = "A", value = 8 },
                  electricity["current-l1"])
    end)



    it("calculates 'delivered' as the sum of both tariffs", function()
      local parser = Parser.new()
      local datagram = parse_telegram(parser, telegrams[1])
      local electricity = datagram["E0000000000000001"]

      assert.equals(electricity["delivered-t1"].value + electricity["delivered-t2"].value,
                    electricity["delivered"].value)
      assert.equals(electricity["delivered-t1"].unit, electricity["delivered"].unit)
    end)



    it("calculates 'returned' as the sum of both tariffs", function()
      local parser = Parser.new()
      local datagram = parse_telegram(parser, telegrams[1])
      local electricity = datagram["E0000000000000001"]

      assert.equals(electricity["returned-t1"].value + electricity["returned-t2"].value,
                    electricity["returned"].value)
    end)



    it("calculates 'power' as power-in minus power-out", function()
      local parser = Parser.new()
      local datagram = parse_telegram(parser, telegrams[1])
      local electricity = datagram["E0000000000000001"]

      assert.equals(electricity["power-in"].value - electricity["power-out"].value,
                    electricity["power"].value)
    end)



    it("parses the gas sub-device, keyed by its own equipment-identifier", function()
      local parser = Parser.new()
      local datagram = parse_telegram(parser, telegrams[1])
      local gas = datagram["G0000000000000002"]

      assert.equals("gas", gas.type)
      assert.equals(1, gas.mbus)
      assert.same({ description = "Gas delivered to client in m3", unit = "m3", value = 13038.495 },
                  gas["delivered-total"])
    end)



    it("parses multiple telegrams in sequence, resetting its buffer between them", function()
      local parser = Parser.new()
      local timestamps = {}

      for _, lines in ipairs(telegrams) do
        local datagram = parse_telegram(parser, lines)
        assert.is.table(datagram)
        timestamps[#timestamps + 1] = datagram["E0000000000000001"].timestamp
      end

      assert.equals(#telegrams, #timestamps)
      -- each telegram carries its own, increasing timestamp
      assert.is_true(timestamps[2] > timestamps[1])
      assert.is_true(timestamps[3] > timestamps[2])
    end)

  end)

end)
