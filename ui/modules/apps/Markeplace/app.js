(function () {
  'use strict';
  angular.module('beamng.apps').directive('beamMarketplace', ['$interval', function ($interval) {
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
        scope.ui = {minimized: false};
        scope.transportError = null;
        scope.setMinimized = function (minimized) {
          scope.ui.minimized = minimized === true;
        };
        scope.toggleMinimized = function () {
          scope.setMinimized(!scope.ui.minimized);
        };
        scope.refresh = function () {
          scope.transportError = null;
          send(boot);
        };
        scope.clock = function (seconds) {
          seconds = Math.max(0, Math.ceil(Number(seconds) || 0));
          return Math.floor(seconds / 60) + ':' + ('0' + (seconds % 60)).slice(-2);
        };
        scope.money = function (value) {
          value = Number(value);
          return isFinite(value) ? '$' + value.toFixed(2) : '—';
        };
        scope.respond = function (action, listing, offer) {
          if (scope.busy || !scope.s || !scope.s.available ||
              ['accept', 'decline'].indexOf(action) < 0 || !listing || !offer) return;
          var listingId = Number(listing.id);
          var offerId = Number(offer.id);
          if (!isFinite(listingId) || listingId <= 0 || Math.floor(listingId) !== listingId ||
              !isFinite(offerId) || offerId <= 0 || Math.floor(offerId) !== offerId) return;
          scope.busy = true;
          scope.transportError = null;
          send('if beamMarketplace then beamMarketplace.action(' + JSON.stringify(action) + ',' +
            JSON.stringify(listingId) + ',' + JSON.stringify(offerId) + ') end');
        };

        scope.$on('MarketplaceState', function (_, state) {
          if (!state || typeof state.available !== 'boolean') return;
          scope.$evalAsync(function () {
            state.listings = asArray(state.listings);
            state.listings.forEach(function (listing) {
              listing.offers = asArray(listing.offers);
            });
            scope.s = state;
            scope.busy = false;
            scope.transportError = null;
          });
        });

        var refreshTimer = $interval(function () {
          if (!scope.busy) scope.refresh();
        }, 3000);
        scope.$on('$destroy', function () {
          $interval.cancel(refreshTimer);
        });
        scope.refresh();
      }
    };
  }]);
}());
