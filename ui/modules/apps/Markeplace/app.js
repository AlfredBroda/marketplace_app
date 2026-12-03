(function () {
  'use strict';
  angular.module('beamng.apps').directive('beamMarketplace', ['$interval', '$translate', function ($interval, $translate) {
    return {
      restrict: 'EA',
      replace: true,
      scope: {},
      templateUrl: '/ui/modules/apps/Markeplace/app.html',
      link: function (scope) {
        function asArray(value) {
          if (Array.isArray(value)) return value;
          if (!value || typeof value !== 'object') return [];
          return Object.keys(value).sort(function (a, b) {
            return Number(a) - Number(b);
          }).map(function (key) { return value[key]; });
        }

        function byAskingPrice(a, b) {
          var aPrice = typeof a.askingPrice === 'number' && isFinite(a.askingPrice) ? a.askingPrice : Infinity;
          var bPrice = typeof b.askingPrice === 'number' && isFinite(b.askingPrice) ? b.askingPrice : Infinity;
          return aPrice === bPrice ? 0 : (aPrice < bPrice ? -1 : 1);
        }

        function mergePrivateListings(state, previous, isRefresh) {
          var canReadListings = state.available && !state.shoppingError;
          var incoming = canReadListings ? asArray(state.privateListings) : [];
          var byId = Object.create(null);
          var result = incoming.map(function (listing) {
            var copy = Object.assign({}, listing);
            byId[copy.id] = copy;
            return copy;
          });
          previous.forEach(function (listing) {
            var current = byId[listing.id];
            if (current) {
              if (listing.unavailable && !isRefresh) current.unavailable = true;
            } else if (!canReadListings || !listing.unavailable || !isRefresh) {
              var retained = Object.assign({}, listing);
              if (canReadListings) retained.unavailable = true;
              byId[retained.id] = retained;
              result.push(retained);
            }
          });
          if (state.unavailableShopId != null && byId[state.unavailableShopId]) {
            byId[state.unavailableShopId].unavailable = true;
          }
          return result.sort(byAskingPrice);
        }

        function send(command) {
          if (typeof bngApi !== 'undefined' && typeof bngApi.engineLua === 'function') {
            bngApi.engineLua(command);
            return true;
          }
          scope.transportError = 'The marketplace app needs BeamNG.drive.';
          scope.busy = false;
          return false;
        }

        var boot = 'if not beamMarketplace then extensions.load("beamMarketplace") end; ' +
          'if beamMarketplace then beamMarketplace.requestState() end';
        scope.s = null;
        scope.busy = false;
        scope.pendingAction = null;
        scope.inspection = {};
        scope.refreshQueued = false;
        scope.refreshInterval = 30000;
        scope.nextUpdateAt = null;
        var storageKey = 'beamMarketplace.minimized';
        var initialStateHandled = false;
        function loadMinimized() {
          try { return window.localStorage.getItem(storageKey) === 'true'; } catch (e) { return false; }
        }
        scope.ui = {minimized: loadMinimized(), hidden: false, tab: 'selling'};
        scope.transportError = null;
        scope.setMinimized = function (minimized) {
          scope.ui.minimized = minimized === true;
          try { window.localStorage.setItem(storageKey, String(scope.ui.minimized)); } catch (e) {}
        };
        scope.toggleMinimized = function () {
          scope.setMinimized(!scope.ui.minimized);
        };
        scope.selectTab = function (tab) {
          if (tab !== 'selling' && tab !== 'buying') return;
          if (scope.s && tab !== 'buying') scope.s.taxiQuote = null;
          scope.ui.tab = tab;
          if (tab === 'buying' && !scope.busy) scope.refresh();
        };
        scope.openTab = function (tab) {
          if (tab !== 'selling' && tab !== 'buying') return;
          scope.setMinimized(false);
          scope.selectTab(tab);
        };
        scope.hasOffers = function () {
          return !!scope.s && scope.s.available && scope.s.listings.some(function (listing) {
            return listing.offers.length > 0;
          });
        };
        scope.availablePrivateCount = function () {
          return scope.s ? scope.s.privateListings.filter(function (listing) {
            return !listing.unavailable;
          }).length : 0;
        };
        scope.refresh = function () {
          if (scope.busy) return;
          scope.transportError = null;
          scope.busy = true;
          scope.nextUpdateAt = Date.now() + scope.refreshInterval;
          send(boot);
        };
        scope.nextUpdateSeconds = function () {
          if (scope.nextUpdateAt === null) return 0;
          return Math.max(0, Math.ceil((scope.nextUpdateAt - Date.now()) / 1000));
        };
        scope.clock = function (seconds) {
          seconds = Math.max(0, Math.ceil(Number(seconds) || 0));
          return Math.floor(seconds / 60) + ':' + ('0' + (seconds % 60)).slice(-2);
        };
        scope.offerRemainingSeconds = function (offer) {
          if (typeof offer.expiresAt !== 'number' || !isFinite(offer.expiresAt)) return null;
          return Math.max(0, Math.ceil(offer.expiresAt - Date.now() / 1000));
        };
        scope.offerExpired = function (offer) {
          return offer.expired || scope.offerRemainingSeconds(offer) === 0;
        };
        scope.money = function (value) {
          value = Number(value);
          return isFinite(value) ? '$' + value.toFixed(2) : '—';
        };
        scope.offerAskingDifference = function (offer, listing) {
          if (typeof offer.value !== 'number' || typeof listing.askingPrice !== 'number') return null;
          return offer.value - listing.askingPrice;
        };
        scope.offerMarketDifference = function (offer, listing) {
          if (typeof offer.value !== 'number' || typeof listing.marketValue !== 'number') return null;
          return offer.value - listing.marketValue;
        };
        scope.offerDifferenceText = function (difference) {
          return (difference < 0 ? '-' : '+') + scope.money(Math.abs(difference));
        };
        scope.isPendingAction = function (action, listing, offer) {
          return !!scope.pendingAction && scope.pendingAction.action === action &&
            scope.pendingAction.listingId === listing.id && scope.pendingAction.offerId === offer.id;
        };
        scope.waitingForListing = function (listing) {
          if (listing.unavailable) return false;
          if (scope.pendingAction && scope.pendingAction.action === 'route' &&
              scope.pendingAction.listingId === listing.id) return true;
          var id = scope.inspection.pendingShopId != null ?
            scope.inspection.pendingShopId : scope.inspection.shopId;
          return id != null && id === listing.id;
        };
        scope.respond = function (action, listing, offer) {
          if (scope.busy || !scope.s || !scope.s.available ||
              ['accept', 'decline'].indexOf(action) < 0 || !listing || !offer ||
              offer.disabled || scope.offerExpired(offer)) return;
          var listingId = Number(listing.id);
          var offerId = Number(offer.id);
          if (!isFinite(listingId) || listingId <= 0 || Math.floor(listingId) !== listingId ||
              !isFinite(offerId) || offerId <= 0 || Math.floor(offerId) !== offerId) return;
          scope.busy = true;
          scope.transportError = null;
          scope.pendingAction = {action: action, listingId: listingId, offerId: offerId};
          if (!send('if beamMarketplace then beamMarketplace.action(' + JSON.stringify(action) + ',' +
              JSON.stringify(listingId) + ',' + JSON.stringify(offerId) + ') end')) {
            scope.pendingAction = null;
          }
        };

        scope.privateAction = function (action, listing) {
          if (scope.busy || !scope.s || !scope.s.available || scope.s.shoppingError || scope.inspection.error ||
              !listing || listing.unavailable || (action === 'route' && scope.waitingForListing(listing)) ||
              ['route', 'quote', 'taxi'].indexOf(action) < 0) return;
          var id = Number(listing.id);
          if (!isFinite(id) || id < 0 || Math.floor(id) !== id) return;
          var quote = scope.s.taxiQuote;
          if (action === 'taxi' && (!quote || quote.id !== id ||
              typeof quote.fare !== 'number' || !isFinite(quote.fare) || quote.fare < 0)) return;
          scope.busy = true;
          scope.transportError = null;
          scope.pendingAction = {action: action, listingId: id};
          var fare = action === 'taxi' ? ',' + JSON.stringify(quote.fare) : '';
          if (!send('if beamMarketplace then beamMarketplace.shoppingAction(' + JSON.stringify(action) + ',' +
              JSON.stringify(id) + fare + ') end')) {
            scope.pendingAction = null;
          }
        };
        scope.cancelTaxi = function () {
          if (scope.s && !scope.busy) scope.s.taxiQuote = null;
        };

        scope.$on('MarketplaceState', function (_, state) {
          if (!state || typeof state.available !== 'boolean') return;
          scope.$evalAsync(function () {
            var refreshQueued = scope.refreshQueued;
            scope.refreshQueued = false;
            state.listings = asArray(state.listings);
            state.privateListings = mergePrivateListings(state, scope.s ? scope.s.privateListings : [], !scope.pendingAction);
            if (state.inspection) scope.inspection = state.inspection;
            if (scope.ui.tab !== 'buying' || !state.available || state.shoppingError ||
                (state.taxiQuote && !state.privateListings.some(function (listing) {
                  return listing.id === state.taxiQuote.id && !listing.unavailable;
                }))) state.taxiQuote = null;
            state.listings.forEach(function (listing) {
              listing.offers = asArray(listing.offers);
            });
            scope.s = state;
            if (!initialStateHandled) {
              initialStateHandled = true;
              if (state.listings.length === 0) scope.setMinimized(true);
            }
            scope.busy = false;
            scope.pendingAction = null;
            scope.nextUpdateAt = (scope.hasOffers() || scope.ui.tab === 'buying') ? Date.now() + scope.refreshInterval : null;
            scope.transportError = null;
            if (refreshQueued) scope.refresh();
          });
        });

        scope.$on('MarketplaceInspectionState', function (_, inspection) {
          if (!inspection || typeof inspection !== 'object') return;
          scope.$evalAsync(function () {
            scope.inspection = inspection;
            if (inspection.error) scope.transportError = inspection.error;
          });
        });

        scope.$on('toastrMsg', function (_, notification) {
          if (notification && scope.inspection.pendingShopId != null &&
              notification.title === $translate.instant('ui.career.inspectVehicle.message.spawnFailed')) {
            send('if beamMarketplace then beamMarketplace.cancelPendingRoute() end');
          }
          if (!notification ||
              notification.title !== $translate.instant('ui.career.vehicleMarketplace.toast.newOffer.title')) return;
          scope.$evalAsync(function () {
            if (scope.busy) {
              scope.refreshQueued = true;
              return;
            }
            scope.refresh();
          });
        });

        scope.$on('ui_router_afterRouteChange', function (_, route) {
          var routeName = route && route.request && route.request.name;
          if (!routeName) return;
          scope.$evalAsync(function () {
            scope.ui.hidden = routeName !== 'play';
          });
        });

        // Selling without offers can skip fallback polling; buying needs current shop snapshots.
        var refreshTimer = $interval(function () {
          if ((scope.hasOffers() || scope.ui.tab === 'buying') && !scope.busy && !(scope.s && scope.s.taxiQuote) &&
              scope.nextUpdateAt !== null && Date.now() >= scope.nextUpdateAt) scope.refresh();
        }, 1000);
        scope.$on('$destroy', function () {
          $interval.cancel(refreshTimer);
        });
        scope.refresh();
      }
    };
  }]);
}());
