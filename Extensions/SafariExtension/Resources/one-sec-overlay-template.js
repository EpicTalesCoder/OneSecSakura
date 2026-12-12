(function(global) {
    global.OneSecOverlayTemplate = `
<div id="one-sec" class="one-sec-overlay">
  <div class="one-sec-overlay__content">
    <img id="one-sec-header-image" class="one-sec-overlay__image" alt="one sec × Sakura">
    <h1 id="one-sec-title" class="one-sec-overlay__title"></h1>
    <h1 id="one-sec-attempt-count" class="one-sec-overlay__attempts"></h1>
    <h3 id="one-sec-subtitle" class="one-sec-overlay__subtitle"></h3>
  </div>
  <div class="one-sec-overlay__actions">
    <button id="one-sec-close-tab-button" class="one-sec-overlay__button one-sec-overlay__button--close-tab" type="button"></button>
    <button id="one-sec-unlock-button" class="one-sec-overlay__button one-sec-overlay__button--intervention" type="button"></button>
  </div>
</div>`.trim();
})(window);
