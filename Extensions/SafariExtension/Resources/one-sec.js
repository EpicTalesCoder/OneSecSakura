var currentHostName = "";
var alreadyAskedForPermission = false;
var visibleTimeAnchor = Date.now();
var currentOverlayMode = null;
var websiteCheckRequestID = 0;

var overlayHostElementId = "one-sec-shadow-host";
var overlayElementId = "one-sec";
var pageLockStyleElementId = "one-sec-page-lock-style";
var pageLockClassName = "one-sec-page-locked";
var defaultOverlayMode = "default";
var reInterventionOverlayMode = "reintervention";

setInterval(keepaliveTimer, 5000);

function getOverlayHost() {
    return document.getElementById(overlayHostElementId);
}

function getOverlayShadowRoot() {
    var host = getOverlayHost();
    return host ? host.shadowRoot : null;
}

function getOverlayElement() {
    var shadowRoot = getOverlayShadowRoot();
    return shadowRoot ? shadowRoot.getElementById(overlayElementId) : null;
}

function ensurePageLockStyle() {
    if (!document.documentElement) {
        return null;
    }

    var overlay = getOverlayElement();
    if (!overlay) {
        return null;
    }

    var style = document.getElementById(pageLockStyleElementId) || document.createElement("style");
    style.id = pageLockStyleElementId;
    var backgroundColor = window.getComputedStyle(overlay).backgroundColor || "rgb(41, 48, 59)";
    style.textContent = `
html.${pageLockClassName},
html.${pageLockClassName} body {
    overflow: hidden !important;
    background: ${backgroundColor} !important;
}

html.${pageLockClassName} body {
    filter: blur(28px) grayscale(100%) !important;
    pointer-events: none !important;
    user-select: none !important;
    -webkit-user-select: none !important;
}
`.trim();

    if (!style.isConnected) {
        (document.head || document.documentElement).appendChild(style);
    }

    return style;
}

function setPageContentLocked(isLocked) {
    if (!document.documentElement) {
        return;
    }

    if (isLocked) {
        ensurePageLockStyle();
        document.documentElement.classList.add(pageLockClassName);
    } else {
        document.documentElement.classList.remove(pageLockClassName);
    }
}

function isOverlayVisible() {
    var overlay = getOverlayElement();
    return overlay != null && overlay.classList.contains("is-visible");
}

function keepaliveTimer() {
    if (!document.hidden) {
        flushVisibleTimeDelta();
        checkIfAllowedToViewWebsite();
    }
}

function flushVisibleTimeDelta() {
    if (document.hidden || isOverlayVisible()) {
        visibleTimeAnchor = Date.now();
        return;
    }

    var now = Date.now();
    var deltaSeconds = (now - visibleTimeAnchor) / 1000;
    visibleTimeAnchor = now;

    if (deltaSeconds > 0) {
        browser.runtime.sendMessage({
            websiteVisibleSecondsDelta: deltaSeconds,
            url: window.location.href
        });
    }
}

function preventDefaultIfCancelable(event) {
    if (event && event.cancelable) {
        event.preventDefault();
    }
}

function preventOverlayScroll(event) {
    preventDefaultIfCancelable(event);
}

function preventDocumentScrollIfOverlayVisible(event) {
    if (!isOverlayVisible()) {
        return;
    }
    preventDefaultIfCancelable(event);
}

function preventScrollKeysIfOverlayVisible(event) {
    if (!isOverlayVisible()) {
        return;
    }

    var key = event.key;
    if (key === " " ||
        key === "Spacebar" ||
        key === "ArrowUp" ||
        key === "ArrowDown" ||
        key === "ArrowLeft" ||
        key === "ArrowRight" ||
        key === "PageUp" ||
        key === "PageDown" ||
        key === "Home" ||
        key === "End") {
        preventDefaultIfCancelable(event);
    }
}

if (window.top === window) {
    browser.runtime.onMessage.addListener(function(message) {
        if (message && message.websiteAdded === true) {
            return checkIfAllowedToViewWebsite();
        }
    });

    if (currentHostName !== window.location.hostname) {
        currentHostName = window.location.hostname;
    }

    document.addEventListener("visibilitychange", handleVisibilityChange, false);

    try {
        document.addEventListener("wheel", preventDocumentScrollIfOverlayVisible, { passive: false, capture: true });
        document.addEventListener("touchmove", preventDocumentScrollIfOverlayVisible, { passive: false, capture: true });
    } catch (error) {
        document.addEventListener("wheel", preventDocumentScrollIfOverlayVisible, true);
        document.addEventListener("touchmove", preventDocumentScrollIfOverlayVisible, true);
    }

    document.addEventListener("keydown", preventScrollKeysIfOverlayVisible, true);

    var initializeOverlayHandling = function() {
        checkIfAllowedToViewWebsite();
        handleVisibilityChange();
    };

    if (document.readyState === "complete" || document.readyState === "interactive") {
        initializeOverlayHandling();
    } else {
        window.addEventListener("DOMContentLoaded", initializeOverlayHandling, { once: true });
    }
}

function ensureOneSecOverlay(mode) {
    var overlay = getOverlayElement();

    if (overlay == null || currentOverlayMode !== mode) {
        hideOneSecOverlay();
        overlay = createOneSecOverlay(mode);
    }

    return overlay;
}

function createOneSecOverlay(mode) {
    if (!document.documentElement) {
        return null;
    }

    currentOverlayMode = mode;

    var host = document.createElement("div");
    host.id = overlayHostElementId;
    host.style.cssText = "all: initial !important; position: fixed !important; inset: 0 !important; z-index: 2147483647 !important;";

    var shadowRoot = host.attachShadow({ mode: "open" });

    var stylesheetLink = document.createElement("link");
    stylesheetLink.rel = "stylesheet";
    stylesheetLink.href = browser.runtime.getURL("one-sec-overlay.css");
    stylesheetLink.addEventListener("load", function() {
        if (isOverlayVisible()) {
            setPageContentLocked(true);
        }
    });
    shadowRoot.appendChild(stylesheetLink);

    var template = document.createElement("template");
    template.innerHTML = window.OneSecOverlayTemplate;

    var overlay = template.content.firstElementChild;
    if (!overlay) {
        return null;
    }

    var unlockButton = overlay.querySelector("#one-sec-unlock-button");
    var closeTabButton = overlay.querySelector("#one-sec-close-tab-button");

    if (unlockButton) {
        unlockButton.addEventListener("click", showOneSecAnimationIfRequired);
    }
    if (closeTabButton) {
        closeTabButton.addEventListener("click", closeCurrentTab);
    }

    try {
        overlay.addEventListener("wheel", preventOverlayScroll, { passive: false });
        overlay.addEventListener("touchmove", preventOverlayScroll, { passive: false });
    } catch (error) {
        overlay.addEventListener("wheel", preventOverlayScroll, false);
        overlay.addEventListener("touchmove", preventOverlayScroll, false);
    }

    shadowRoot.appendChild(overlay);
    document.documentElement.appendChild(host);

    applyOverlayMode(overlay, mode);
    return overlay;
}

function applyOverlayMode(overlay, mode) {
    overlay.classList.remove("one-sec-overlay--default", "one-sec-overlay--reintervention");
    overlay.classList.add(mode === reInterventionOverlayMode ? "one-sec-overlay--reintervention" : "one-sec-overlay--default");

    var image = overlay.querySelector("#one-sec-header-image");
    var unlockButton = overlay.querySelector("#one-sec-unlock-button");
    var closeTabButton = overlay.querySelector("#one-sec-close-tab-button");

    if (mode === reInterventionOverlayMode) {
        if (image) {
            image.src = browser.runtime.getURL("images/hourglass-illu.png");
        }
        if (closeTabButton) {
            closeTabButton.textContent = "Close tab";
        }
    } else {
        if (image) {
            image.src = browser.runtime.getURL("images/header-reading.png");
        }
        if (closeTabButton) {
            closeTabButton.textContent = "";
        }
    }

    if (unlockButton) {
        unlockButton.textContent = "Continue in one sec to unlock";
    }
}

function showOneSecOverlay(openAttemptsLast24hr, showReInterventionShield) {
    var mode = showReInterventionShield ? reInterventionOverlayMode : defaultOverlayMode;
    var overlay = ensureOneSecOverlay(mode);
    if (!overlay) {
        return;
    }

    var host = window.location.hostname || "this website";
    var title = overlay.querySelector("#one-sec-title");
    var attempts = overlay.querySelector("#one-sec-attempt-count");
    var subtitle = overlay.querySelector("#one-sec-subtitle");

    overlay.classList.add("is-visible");
    setPageContentLocked(true);

    if (showReInterventionShield) {
        title.textContent = "Do you still need " + host + "?";
        attempts.textContent = openAttemptsLast24hr + " open attempts in the last 24 hours.";
    } else {
        attempts.textContent = openAttemptsLast24hr + "×";
        subtitle.textContent = "Attempts to open " + host + " within 24h.";
    }
}

function hideOneSecOverlay() {
    setPageContentLocked(false);

    var overlayHost = getOverlayHost();
    if (overlayHost != null) {
        overlayHost.remove();
    }

    currentOverlayMode = null;
}

function checkIfAllowedToViewWebsite() {
    var requestID = ++websiteCheckRequestID;
    var sending = browser.runtime.sendMessage({ didOpenUrl: window.location.href });
    return sending.then(function(message) {
        if (requestID === websiteCheckRequestID && message) {
            handleResponse(message);
        }
    }, handleError);
}

function showOneSecAnimationIfRequired() {
    browser.runtime.sendMessage({ requestingBreathingExerciseForURL: window.location.href })
        .then(function(response) {
            if (response && response.deepLink) {
                window.location.href = response.deepLink;
            }
        }, handleError);
}

function closeCurrentTab() {
    browser.runtime.sendMessage({ closeCurrentTab: true });
}

function handleResponse(message) {
    if (!message) {
        return;
    }

    if (message["askUserForPermission"]) {
        if (!alreadyAskedForPermission) {
            var granted = confirm("Do you want to enable one sec × Sakura for " + window.location.hostname + "?");
            browser.runtime.sendMessage({ permission: granted, url: window.location.href });
            alreadyAskedForPermission = true;
            checkIfAllowedToViewWebsite();
        }
        return;
    }

    if (message["allowedToViewWebsite"]) {
        hideOneSecOverlay();
        browser.runtime.sendMessage({ keepAlive: window.location.href });
        return;
    }

    if ("openAttemptsLast24h" in message) {
        showOneSecOverlay(message["openAttemptsLast24h"], message["showReInterventionShield"] === true);
    }
}

function handleError(error) {
    console.log("one sec error: " + error);
}

function handleVisibilityChange() {
    if (document.hidden) {
        flushVisibleTimeDelta();
    } else {
        visibleTimeAnchor = Date.now();
    }

    browser.runtime.sendMessage({ handleVisibilityChange: document.hidden });

    if (document.hidden) {
        var overlay = getOverlayElement();
        if (overlay == null || !overlay.classList.contains("is-visible")) {
            browser.runtime.sendMessage({ didCloseUrl: window.location.href });
        }
    } else {
        checkIfAllowedToViewWebsite();
    }
}
