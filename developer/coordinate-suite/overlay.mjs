// Local overlay only. Keep the release tree and the shared checkout byte-identical.
import assert from 'node:assert/strict'

export function overlay(source) {
  const newline = source.includes('\r\n') ? '\r\n' : '\n'
  function insert(marker, body) {
    assert.equal(source.split(marker).length, 2, 'Incompatible Partner entry: ' + marker)
    source = source.replace(marker, body.replaceAll('\n', newline) + newline + marker)
  }
  insert('App.init({', `-- Optional Coordinate Suite with standard origin recovery and same-level target retries. Absence or initialization failure must leave Partner usable.
local surveyOK, coordinates = pcall(function()
    local test = require("coordinate_test")
    test.install(function()
        return not ready and start_at == nil and not Ride.busy() and not Offer.pending()
            and Services.active == nil and jump_until == nil and not Services.mission
    end,function(request)
        if not Ride.startSurvey or refusal() or not Ride.startSurvey(request) then return false end
        ready=true
        return true
    end)
    return test
end)
if not surveyOK then log("Survey unavailable " .. tostring(coordinates)) end`)
  insert('        Pick.forget_world()', '        if surveyOK then pcall(coordinates.stop,"World changed",true) end')
  insert('    Pilot.tick()', '    if surveyOK then pcall(coordinates.tick,dt) end')
  insert('    pcall(Pilot.unload)', '    if surveyOK then pcall(coordinates.stop,"Partner unloaded") end')
  return source
}
