var tabToUrl = {};

browser.runtime.onMessage.addListener((request, sender, sendResponse) => {
    if (sender && sender.tab && sender.tab.id != null && sender.tab.url) {
        tabToUrl[sender.tab.id] = sender.tab.url;
    }

    if (request && request.closeCurrentTab === true) {
        if (sender && sender.tab && sender.tab.id != null) {
            browser.tabs.remove(sender.tab.id);
        }
        sendResponse({ didCloseTab: true });
        return true;
    }

    browser.runtime.sendNativeMessage("application.id", { request }, function(response) {
        sendResponse(response);
    });
    return true;
});

browser.tabs.onRemoved.addListener(function(tabId) {
    var url = tabToUrl[tabId];
    if (url) {
        browser.runtime.sendNativeMessage("application.id", { request: { didCloseUrl: url } });
        delete tabToUrl[tabId];
    }
});

browser.tabs.onUpdated.addListener(function(tabId, changeInfo, tab) {
    if (tab && tab.url) {
        tabToUrl[tabId] = tab.url;
    }
});
