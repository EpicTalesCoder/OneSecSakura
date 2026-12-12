document.addEventListener("visibilitychange", handleVisibilityChange, false);
document.addEventListener("DOMContentLoaded", handleVisibilityChange, false);

document.getElementById("addWebsiteButton").addEventListener("click", addWebsite);
document.getElementById("launch-one-sec").addEventListener("click", launchOneSec);

function handleVisibilityChange() {
    browser.tabs.query({ currentWindow: true, active: true })
        .then(evaluateActiveTabs)
        .catch(handleError);
}

function evaluateActiveTabs(tabs) {
    var tab = tabs && tabs[0];
    if (tab && tab.url) {
        browser.runtime.sendMessage({ isSetUpForUrl: tab.url })
            .then(handleResponse, handleError);
    }
}

function handleError(error) {
    console.log("Error: " + error);
}

function handleResponse(message) {
    if (!message || !("isSetUp" in message)) {
        return;
    }

    document.getElementById("connecting").style.display = "none";

    if (message["isSetUp"]) {
        document.getElementById("issetup").style.display = "block";
        document.getElementById("isnotsetup").style.display = "none";

        var timeSaved = message["timeSaved"];
        if (timeSaved) {
            document.getElementById("time-saved-label").style.display = "block";
            document.getElementById("time-saved").textContent = timeSaved;
        } else {
            document.getElementById("time-saved-label").style.display = "none";
        }
    } else {
        document.getElementById("issetup").style.display = "none";
        document.getElementById("isnotsetup").style.display = "block";
    }

    for (var el of document.getElementsByClassName("domain-name")) {
        el.textContent = message["url"] || "";
    }
}

function addWebsite() {
    browser.tabs.query({ currentWindow: true, active: true })
        .then(addActiveWebsite)
        .catch(handleError);
}

function addActiveWebsite(tabs) {
    var tab = tabs && tabs[0];
    if (tab && tab.url) {
        return browser.runtime.sendMessage({ addWebsite: tab.url })
            .then(function(message) {
                return handleResponseForAddingWebsite(message, tab.id);
            });
    }
}

function handleResponseForAddingWebsite(message, tabID) {
    if (!message || message.websiteAdded !== true) {
        return;
    }

    handleVisibilityChange();
    if (tabID != null) {
        return browser.tabs.sendMessage(tabID, { websiteAdded: true });
    }
}

function launchOneSec() {
    browser.runtime.sendMessage({ openOneSec: window.location.href })
        .then(function(response) {
            if (response && response.deepLink) {
                browser.tabs.create({ url: response.deepLink });
            }
        }, handleError);
}
