// Injected into the real SketchUp HtmlDialog; development only.
window.planCatalogAudit = function (ids) {
  var index = 0;
  window.planCatalogAuditNext = function () {
    var id, search, tile, attempts = 0;
    if (index >= ids.length) {
      sketchup.sync('catalog-audit:' + JSON.stringify({ done: true }));
      return;
    }
    id = ids[index++];
    search = document.getElementById('search');
    search.value = id;
    search.dispatchEvent(new Event('input', { bubbles: true }));
    tile = document.querySelector('.tile[data-id="' + encodeURIComponent(id) + '"]');
    if (!tile) {
      sketchup.sync('catalog-audit:' + JSON.stringify({ id: id, error: 'Catalog card was not rendered' }));
      return;
    }
    tile.click();
    function place() {
      var button = document.getElementById('dockPlace'), preserved;
      if (!button || button.disabled) {
        if (++attempts < 40) { window.setTimeout(place, 50); return; }
        sketchup.sync('catalog-audit:' + JSON.stringify({ id: id, error: 'Place remained unavailable' }));
        return;
      }
      // Reproduce the focus/status race on every card, using real DOM nodes.
      button.dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
      CD.updatePlacement({ active: false });
      preserved = document.documentElement.contains(button);
      button.dispatchEvent(new MouseEvent('mouseup', { bubbles: true }));
      button.click();
      window.setTimeout(function () {
        sketchup.sync('catalog-audit:' + JSON.stringify({ id: id, button_preserved: preserved }));
      }, 100);
    }
    window.setTimeout(place, 50);
  };
  window.setTimeout(window.planCatalogAuditNext, 500);
};
