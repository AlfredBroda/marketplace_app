'use strict';

var assert = require('assert');
var directive;
var intervalCallback;
var handlers = {};
var commands = [];
var now = 1000000;
var intervalActive = false;
var storage = {};

Date.now = function () { return now; };
global.window = {localStorage: {
  getItem: function (key) { return storage[key]; },
  setItem: function (key, value) { storage[key] = value; }
}};
global.angular = {
  module: function () {
    return {directive: function (_, definition) { directive = definition[definition.length - 1]; }};
  }
};
global.bngApi = {engineLua: function (command) { commands.push(command); }};

require('../ui/modules/apps/Markeplace/app.js');
var interval = function (callback) { intervalCallback = callback; intervalActive = true; return 1; };
interval.cancel = function () { intervalActive = false; };
['false', 'true'].forEach(function (savedMinimized) {
  storage['beamMarketplace.minimized'] = savedMinimized;
  var testScope = {
    $on: function (name, callback) { handlers[name] = callback; },
    $evalAsync: function (callback) { callback(); }
  };
  directive(interval, {instant: function (key) { return key; }}).link(testScope);
  handlers.MarketplaceState(null, {available: true, listings: []});
  assert.strictEqual(testScope.ui.minimized, savedMinimized === 'true');
  assert.strictEqual(storage['beamMarketplace.minimized'], savedMinimized);
});
delete storage['beamMarketplace.minimized'];
var scope = {
  $on: function (name, callback) { handlers[name] = callback; },
  $evalAsync: function (callback) { callback(); }
};
directive(interval, {instant: function (key) { return key; }}).link(scope);

var offer = {id: 5, expiresAt: 1010};
var listing = {id: 9, offers: [offer]};
handlers.MarketplaceState(null, {available: false, listings: []});
assert.strictEqual(scope.ui.minimized, false);
assert.strictEqual(storage['beamMarketplace.minimized'], undefined);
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

scope.selectTab('buying');
assert.strictEqual(scope.ui.tab, 'buying');
assert.strictEqual(scope.busy, true);
handlers.MarketplaceState(null, {
  available: true, listings: [], privateListings: {'1': {id: 20}}
});
assert.strictEqual(scope.s.privateListings.length, 1);
assert.strictEqual(scope.nextUpdateSeconds(), 30);
handlers.MarketplaceState(null, {
  available: true,
  listings: [{id: 1, askingPrice: 9000}, {id: 2, askingPrice: 1000}],
  privateListings: [
    {id: 21, askingPrice: 9000}, {id: 22}, {id: 23, askingPrice: 1000},
    {id: 24, askingPrice: 0}, {id: 25, askingPrice: 1000}, {id: 26, askingPrice: NaN}
  ]
});
assert.deepStrictEqual(scope.s.privateListings.map(function (item) { return item.id; }), [24, 23, 25, 21, 22, 26, 20]);
assert.strictEqual(scope.availablePrivateCount(), 6);
assert.deepStrictEqual(scope.s.listings.map(function (item) { return item.id; }), [1, 2]);
commandCount = commands.length;
now += 30000;
intervalCallback();
assert.strictEqual(commands.length, commandCount + 1);
handlers.MarketplaceState(null, {available: true, listings: []});
assert.strictEqual(scope.s.privateListings.length, 6);
assert(scope.s.privateListings.every(function (item) { return item.unavailable; }));
handlers.MarketplaceState(null, {available: true, listings: []});
assert.deepStrictEqual(scope.s.privateListings, []);
scope.selectTab('selling');
commandCount = commands.length;
now += 30000;
intervalCallback();
assert.strictEqual(commands.length, commandCount);

var activeOffer = {id: 6, expiresAt: now / 1000 + 60};
handlers.MarketplaceState(null, {available: true, listings: [{id: 9, offers: [activeOffer]}]});
if (handlers.physicsStateChanged) handlers.physicsStateChanged(null, false);
assert.strictEqual(intervalActive, true);
commandCount = commands.length;
now += 30000;
assert.strictEqual(scope.offerRemainingSeconds(activeOffer), 30);
assert.strictEqual(scope.nextUpdateSeconds(), 0);
intervalCallback();
assert.strictEqual(commands.length, commandCount + 1);
handlers.MarketplaceState(null, {available: true, listings: []});
scope.setMinimized(true);
scope.openTab('buying');
assert.strictEqual(scope.ui.minimized, false);
assert.strictEqual(scope.ui.tab, 'buying');
assert.strictEqual(storage['beamMarketplace.minimized'], 'false');
assert.strictEqual(scope.busy, true);
handlers.MarketplaceState(null, {available: true, listings: []});
scope.setMinimized(true);
scope.openTab('selling');
assert.strictEqual(scope.ui.minimized, false);
assert.strictEqual(scope.ui.tab, 'selling');
assert.strictEqual(storage['beamMarketplace.minimized'], 'false');
scope.setMinimized(true);
scope.openTab('invalid');
assert.strictEqual(scope.ui.minimized, true);
assert.strictEqual(scope.ui.tab, 'selling');

scope.openTab('buying');
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [{id: 20}]});
var privateListing = scope.s.privateListings[0];
scope.privateAction('route', privateListing);
assert.strictEqual(commands[commands.length - 1], 'if beamMarketplace then beamMarketplace.shoppingAction("route",20) end');
assert.strictEqual(scope.waitingForListing(privateListing), true);
commandCount = commands.length;
scope.privateAction('quote', privateListing);
assert.strictEqual(commands.length, commandCount);
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [privateListing], inspection: {pendingShopId: 20}});
assert.strictEqual(scope.waitingForListing(privateListing), true);
handlers.MarketplaceInspectionState(null, {shopId: 20});
assert.strictEqual(scope.waitingForListing(privateListing), true);
assert.strictEqual(scope.waitingForListing({id: 20, unavailable: true}), false);
scope.privateAction('route', privateListing);
assert.strictEqual(commands.length, commandCount);
handlers.MarketplaceInspectionState(null, {shopId: 21});
assert.strictEqual(scope.waitingForListing(privateListing), false);
handlers.MarketplaceInspectionState(null, {shopId: 20});
handlers.MarketplaceInspectionState(null, {});
assert.strictEqual(scope.waitingForListing(privateListing), false);
handlers.MarketplaceInspectionState(null, {pendingShopId: 20});
handlers.toastrMsg(null, {title: 'ui.career.inspectVehicle.message.spawnFailed'});
assert.strictEqual(commands[commands.length - 1], 'if beamMarketplace then beamMarketplace.cancelPendingRoute() end');
handlers.MarketplaceInspectionState(null, {});
commandCount = commands.length;
scope.privateAction('taxi', privateListing);
assert.strictEqual(commands.length, commandCount);
scope.privateAction('quote', privateListing);
assert.strictEqual(commands[commands.length - 1], 'if beamMarketplace then beamMarketplace.shoppingAction("quote",20) end');
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [privateListing], taxiQuote: {id: 20, fare: 12.5}});
commandCount = commands.length;
now += 30000;
intervalCallback();
assert.strictEqual(commands.length, commandCount);
scope.privateAction('taxi', {id: 21});
assert.strictEqual(commands.length, commandCount);
scope.privateAction('taxi', privateListing);
assert.strictEqual(commands[commands.length - 1], 'if beamMarketplace then beamMarketplace.shoppingAction("taxi",20,12.5) end');
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [privateListing], taxiQuote: {id: 20, fare: 15}});
scope.cancelTaxi();
assert.strictEqual(scope.s.taxiQuote, null);
scope.privateAction('quote', privateListing);
scope.selectTab('selling');
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [privateListing], taxiQuote: {id: 20, fare: 15}});
assert.strictEqual(scope.s.taxiQuote, null);

scope.selectTab('buying');
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [{id: 30, name: 'Car', askingPrice: 500}]});
privateListing = scope.s.privateListings[0];
scope.privateAction('route', privateListing);
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [], unavailableShopId: 30, taxiQuote: {id: 30, fare: 10}});
assert.strictEqual(scope.s.privateListings[0].name, 'Car');
assert.strictEqual(scope.s.privateListings[0].unavailable, true);
assert.strictEqual(scope.availablePrivateCount(), 0);
assert.strictEqual(scope.s.taxiQuote, null);
commandCount = commands.length;
scope.privateAction('quote', scope.s.privateListings[0]);
assert.strictEqual(commands.length, commandCount);
scope.privateAction('route', {id: 40});
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: []});
assert.strictEqual(scope.s.privateListings[0].unavailable, true);
handlers.MarketplaceState(null, {available: false, error: 'Marketplace unavailable'});
assert.strictEqual(scope.s.privateListings[0].unavailable, true);
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [], shoppingError: 'Shopping unavailable'});
assert.strictEqual(scope.s.privateListings[0].unavailable, true);
scope.refresh();
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: []});
assert.strictEqual(scope.s.privateListings.length, 0);

handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [{id: 31, askingPrice: 100}]});
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: []});
assert.strictEqual(scope.s.privateListings[0].unavailable, true);
handlers.MarketplaceState(null, {available: true, listings: [], privateListings: [{id: 31, askingPrice: 200}]});
assert.strictEqual(scope.s.privateListings[0].unavailable, undefined);
assert.strictEqual(scope.s.privateListings[0].askingPrice, 200);
handlers.$destroy();

console.log('all marketplace countdown tests passed');
