'use strict';

var assert = require('assert');
var directive;
var intervalCallback;
var handlers = {};
var commands = [];
var now = 1000000;

Date.now = function () { return now; };
global.angular = {
  module: function () {
    return {directive: function (_, definition) { directive = definition[definition.length - 1]; }};
  }
};
global.bngApi = {engineLua: function (command) { commands.push(command); }};

require('../ui/modules/apps/Markeplace/app.js');
var interval = function (callback) { intervalCallback = callback; return 1; };
interval.cancel = function () {};
var scope = {
  $on: function (name, callback) { handlers[name] = callback; },
  $evalAsync: function (callback) { callback(); }
};
directive(interval, {instant: function () {}}).link(scope);

var offer = {id: 5, expiresAt: 1010};
var listing = {id: 9, offers: [offer]};
handlers.MarketplaceState(null, {available: true, listings: [listing]});
assert.strictEqual(scope.clock(scope.offerRemainingSeconds(offer)), '0:10');
now += 4000;
intervalCallback();
assert.strictEqual(scope.clock(scope.offerRemainingSeconds(offer)), '0:06');
assert.strictEqual(scope.offerExpired(offer), false);

now += 6000;
intervalCallback();
assert.strictEqual(scope.offerRemainingSeconds(offer), 0);
assert.strictEqual(scope.offerExpired(offer), true);
var commandCount = commands.length;
scope.respond('accept', listing, offer);
assert.strictEqual(commands.length, commandCount);

var renewedOffer = {id: 5, expiresAt: 1030};
handlers.MarketplaceState(null, {available: true, listings: [{id: 9, offers: [renewedOffer]}]});
assert.strictEqual(scope.offerRemainingSeconds(renewedOffer), 20);
assert.strictEqual(scope.offerExpired(renewedOffer), false);
assert.strictEqual(scope.offerRemainingSeconds({}), null);
assert.strictEqual(scope.offerExpired({}), false);
assert.strictEqual(scope.offerExpired({expired: true}), true);

console.log('all marketplace countdown tests passed');
