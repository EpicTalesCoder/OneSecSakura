#!/usr/bin/env node
/**
 * Real Chromium E2E test (Playwright) for Extensions/SafariExtension/Resources:
 * - Verifies one-sec.js + one-sec-overlay-template.js + one-sec-overlay.css:
 *   1. Shadow DOM overlay injection & default mode UI + loaded header image
 *   2. Blur + grayscale page content lock (`html.one-sec-page-locked`) & scroll prevention
 *   3. "Continue in one sec to unlock" -> requestingBreathingExerciseForURL deepLink flow
 *   4. Website unlock -> removes overlay & blur/grayscale + fires keepAlive & websiteVisibleSecondsDelta
 *   5. Re-Intervention shield mode (`showReInterventionShield: true`) -> hourglass image + Close tab action
 * - Verifies popup.html + popup.js + popup.css:
 *   1. Unconfigured site state (`#isnotsetup`)
 *   2. Clicking "Add website to one sec" updates site rules & transitions to `#issetup`
 *   3. Clicking "Open one sec" requests deep link & calls `browser.tabs.create`
 * - Enforces zero console errors and zero uncaught page errors.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import http from "node:http";
import { createRequire } from "node:module";
import path from "node:path";

const require = createRequire(import.meta.url);
let playwright;
try {
    playwright = require("playwright-core");
} catch {
    try {
        playwright = require("playwright");
    } catch {
        playwright = require("/tmp/pw/node_modules/playwright-core");
    }
}

const RESOURCES_DIR = "/home/antigravity/OneSecSakura/Extensions/SafariExtension/Resources";

const MIME_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".js": "application/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".png": "image/png",
    ".json": "application/json; charset=utf-8",
};

function startMockServer() {
    return new Promise((resolve) => {
        const server = http.createServer((req, res) => {
            const urlPath = (req.url || "/").split("?")[0];
            if (urlPath === "/mock-target.html") {
                res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
                res.end(`<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Mock Distracting Feed</title>
</head>
<body style="background: #ffffff; color: #111111; min-height: 2000px;">
  <main id="feed">
    <h1>Mock Social Feed</h1>
    <p>Distracting timeline content that should be blurred and locked during intervention.</p>
  </main>
</body>
</html>`);
                return;
            }

            if (urlPath === "/favicon.ico") {
                res.writeHead(204);
                res.end();
                return;
            }

            const safeRel = path.normalize(urlPath).replace(/^(\.\.(\/|\\|$))+/, "").replace(/^\/+/, "");
            const filePath = path.join(RESOURCES_DIR, safeRel);
            if (!filePath.startsWith(RESOURCES_DIR) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
                console.error("404 Not Found:", urlPath);
                res.writeHead(404);
                res.end("Not Found");
                return;
            }
            const ext = path.extname(filePath);
            res.writeHead(200, { "Content-Type": MIME_TYPES[ext] || "application/octet-stream" });
            fs.createReadStream(filePath).pipe(res);
        });
        server.listen(0, "127.0.0.1", () => {
            const addr = server.address();
            resolve({ server, baseUrl: `http://127.0.0.1:${addr.port}` });
        });
    });
}

async function runTests() {
    const { server, baseUrl } = await startMockServer();
    const executablePath = fs.existsSync("/usr/bin/google-chrome") ? "/usr/bin/google-chrome" : undefined;
    const browser = await playwright.chromium.launch({
        headless: true,
        executablePath,
        args: ["--no-sandbox", "--disable-dev-shm-usage"],
    });

    try {
        // ==============================================================
        // PART A: Content Script Overlay + Page Lock + Re-Intervention E2E
        // ==============================================================
        const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
        const pageErrors = [];
        const consoleErrors = [];
        page.on("pageerror", (err) => pageErrors.push(err.message));
        page.on("console", (msg) => {
            if (msg.type() === "error") consoleErrors.push(msg.text());
        });

        await page.addInitScript(({ baseUrl }) => {
            window.__sentMessages = [];
            window.__listeners = [];
            window.__mockState = {
                allowedToViewWebsite: false,
                openAttemptsLast24h: 4,
                showReInterventionShield: false,
            };

            window.browser = {
                runtime: {
                    getURL(rel) {
                        return `${baseUrl}/${rel.replace(/^\/+/, "")}`;
                    },
                    onMessage: {
                        addListener(fn) {
                            window.__listeners.push(fn);
                        },
                    },
                    sendMessage(payload) {
                        window.__sentMessages.push(payload);
                        if (payload && "didOpenUrl" in payload) {
                            if (window.__mockState.allowedToViewWebsite) {
                                return Promise.resolve({ allowedToViewWebsite: true });
                            }
                            return Promise.resolve({
                                openAttemptsLast24h: window.__mockState.openAttemptsLast24h,
                                showReInterventionShield: window.__mockState.showReInterventionShield,
                            });
                        }
                        if (payload && "requestingBreathingExerciseForURL" in payload) {
                            return Promise.resolve({
                                deepLink: `onesec://safari-intervene?url=${encodeURIComponent(payload.requestingBreathingExerciseForURL)}`,
                            });
                        }
                        if (payload && "closeCurrentTab" in payload) {
                            return Promise.resolve({ didCloseTab: true });
                        }
                        return Promise.resolve({ ok: true });
                    },
                },
            };
        }, { baseUrl });

        await page.goto(`${baseUrl}/mock-target.html`, { waitUntil: "domcontentloaded" });
        await page.addScriptTag({ url: `${baseUrl}/one-sec-overlay-template.js` });
        await page.addScriptTag({ url: `${baseUrl}/one-sec.js` });

        // Wait for Shadow DOM overlay + stylesheet + header image to become visible
        await page.waitForFunction(() => {
            const host = document.getElementById("one-sec-shadow-host");
            const overlay = host?.shadowRoot?.getElementById("one-sec");
            const img = host?.shadowRoot?.getElementById("one-sec-header-image");
            return Boolean(
                overlay &&
                overlay.classList.contains("is-visible") &&
                img &&
                img.complete &&
                img.naturalWidth > 0
            );
        }, { timeout: 5000 });

        const defaultCheck = await page.evaluate(() => {
            const html = document.documentElement;
            const bodyStyle = window.getComputedStyle(document.body);
            const host = document.getElementById("one-sec-shadow-host");
            const sr = host.shadowRoot;
            const overlay = sr.getElementById("one-sec");
            const overlayStyle = window.getComputedStyle(overlay);
            return {
                hasLockClass: html.classList.contains("one-sec-page-locked"),
                bodyFilter: bodyStyle.filter,
                bodyPointerEvents: bodyStyle.pointerEvents,
                bodyOverflow: bodyStyle.overflow,
                overlayDisplay: overlayStyle.display,
                overlayClasses: Array.from(overlay.classList),
                attemptsText: sr.getElementById("one-sec-attempt-count").textContent,
                subtitleText: sr.getElementById("one-sec-subtitle").textContent,
                unlockText: sr.getElementById("one-sec-unlock-button").textContent,
                headerSrc: sr.getElementById("one-sec-header-image").src,
                headerWidth: sr.getElementById("one-sec-header-image").naturalWidth,
            };
        });

        assert.equal(defaultCheck.hasLockClass, true, "Expected html.one-sec-page-locked");
        assert.match(defaultCheck.bodyFilter, /blur\(28px\)/, "Expected body blur(28px)");
        assert.match(defaultCheck.bodyFilter, /grayscale\(1\)|grayscale\(100%\)/, "Expected body grayscale");
        assert.equal(defaultCheck.bodyPointerEvents, "none", "Expected body pointer-events: none");
        assert.equal(defaultCheck.bodyOverflow, "hidden", "Expected body overflow: hidden");
        assert.equal(defaultCheck.overlayDisplay, "flex", "Expected overlay display: flex");
        assert.ok(defaultCheck.overlayClasses.includes("one-sec-overlay--default"), "Expected default overlay class");
        assert.equal(defaultCheck.attemptsText, "4×", "Expected 4× attempt counter");
        assert.match(defaultCheck.subtitleText, /127\.0\.0\.1/, "Expected hostname in subtitle");
        assert.equal(defaultCheck.unlockText, "Continue in one sec to unlock");
        assert.match(defaultCheck.headerSrc, /images\/header-reading\.png$/);
        assert.ok(defaultCheck.headerWidth > 0, "Expected header-reading.png to load");
        console.log("PASS  Default Shadow DOM overlay + blur/grayscale lock + header-reading.png");

        // Intercept deep link click without navigating away from http test page
        await page.route("onesec://**", (route) => route.abort());
        await page.evaluate(() => {
            const sr = document.getElementById("one-sec-shadow-host").shadowRoot;
            sr.getElementById("one-sec-unlock-button").click();
        });
        await page.waitForFunction(() =>
            window.__sentMessages.some((m) => "requestingBreathingExerciseForURL" in m)
        );
        console.log("PASS  Unlock button sends requestingBreathingExerciseForURL message");

        // Test Unlock flow (websiteAdded: true -> allowedToViewWebsite: true)
        await page.evaluate(async () => {
            window.__mockState.allowedToViewWebsite = true;
            for (const fn of window.__listeners) {
                await fn({ websiteAdded: true });
            }
        });

        await page.waitForFunction(() => document.getElementById("one-sec-shadow-host") === null);
        const unlockedCheck = await page.evaluate(() => ({
            hasLockClass: document.documentElement.classList.contains("one-sec-page-locked"),
            bodyFilter: window.getComputedStyle(document.body).filter,
            bodyPointerEvents: window.getComputedStyle(document.body).pointerEvents,
            sentKeepAlive: window.__sentMessages.some((m) => "keepAlive" in m),
        }));
        assert.equal(unlockedCheck.hasLockClass, false, "Expected lock class removed after unlock");
        assert.equal(unlockedCheck.bodyFilter, "none", "Expected blur/grayscale cleared after unlock");
        assert.equal(unlockedCheck.bodyPointerEvents, "auto", "Expected pointer events restored after unlock");
        assert.equal(unlockedCheck.sentKeepAlive, true, "Expected keepAlive message on unlock");

        // Verify visible time delta reporting when flushVisibleTimeDelta() runs after short dwell
        await page.waitForTimeout(120);
        await page.evaluate(() => {
            window.flushVisibleTimeDelta();
        });
        const sentDelta = await page.evaluate(() =>
            window.__sentMessages.find((m) => "websiteVisibleSecondsDelta" in m && m.websiteVisibleSecondsDelta > 0)
        );
        assert.ok(sentDelta, "Expected positive websiteVisibleSecondsDelta message when unlocked");
        console.log("PASS  Unlock removes Shadow DOM + page lock and tracks websiteVisibleSecondsDelta");

        // Test Re-Intervention Shield Mode
        await page.evaluate(async () => {
            window.__mockState.allowedToViewWebsite = false;
            window.__mockState.openAttemptsLast24h = 7;
            window.__mockState.showReInterventionShield = true;
            await window.checkIfAllowedToViewWebsite();
        });

        await page.waitForFunction(() => {
            const sr = document.getElementById("one-sec-shadow-host")?.shadowRoot;
            const img = sr?.getElementById("one-sec-header-image");
            return Boolean(
                sr?.getElementById("one-sec")?.classList.contains("one-sec-overlay--reintervention") &&
                img &&
                img.complete &&
                img.naturalWidth > 0
            );
        });

        const reInterventionCheck = await page.evaluate(() => {
            const sr = document.getElementById("one-sec-shadow-host").shadowRoot;
            const closeBtn = sr.getElementById("one-sec-close-tab-button");
            return {
                title: sr.getElementById("one-sec-title").textContent,
                attempts: sr.getElementById("one-sec-attempt-count").textContent,
                closeText: closeBtn.textContent,
                closeDisplay: window.getComputedStyle(closeBtn).display,
                imgSrc: sr.getElementById("one-sec-header-image").src,
            };
        });
        assert.match(reInterventionCheck.title, /Do you still need/);
        assert.match(reInterventionCheck.attempts, /7 open attempts/);
        assert.equal(reInterventionCheck.closeText, "Close tab");
        assert.equal(reInterventionCheck.closeDisplay, "block");
        assert.match(reInterventionCheck.imgSrc, /images\/hourglass-illu\.png$/);

        await page.evaluate(() => {
            const sr = document.getElementById("one-sec-shadow-host").shadowRoot;
            sr.getElementById("one-sec-close-tab-button").click();
        });
        const closedSent = await page.evaluate(() =>
            window.__sentMessages.some((m) => m.closeCurrentTab === true)
        );
        assert.equal(closedSent, true, "Expected closeCurrentTab message when Close tab clicked");
        console.log("PASS  Re-Intervention shield mode renders hourglass + Close tab action");

        assert.equal(pageErrors.length, 0, `Unexpected page errors in mock-target: ${pageErrors.join("; ")}`);
        assert.equal(consoleErrors.length, 0, `Unexpected console errors in mock-target: ${consoleErrors.join("; ")}`);
        await page.close();

        // ==============================================================
        // PART B: Popup UI (popup.html + popup.js + popup.css) E2E
        // ==============================================================
        const popupPage = await browser.newPage({ viewport: { width: 340, height: 420 } });
        const popupPageErrors = [];
        const popupConsoleErrors = [];
        popupPage.on("pageerror", (err) => popupPageErrors.push(err.message));
        popupPage.on("console", (msg) => {
            if (msg.type() === "error") popupConsoleErrors.push(msg.text());
        });

        await popupPage.addInitScript(() => {
            window.__popupState = {
                isSetUp: false,
                domain: "instagram.com",
                url: "https://instagram.com/explore",
                timeSaved: "14m 20s",
                createdTabs: [],
                tabMessages: [],
            };

            window.browser = {
                tabs: {
                    query() {
                        return Promise.resolve([{ id: 42, url: window.__popupState.url }]);
                    },
                    sendMessage(tabId, msg) {
                        window.__popupState.tabMessages.push({ tabId, msg });
                        return Promise.resolve({ ok: true });
                    },
                    create(opts) {
                        window.__popupState.createdTabs.push(opts);
                        return Promise.resolve({ id: 99 });
                    },
                },
                runtime: {
                    sendMessage(msg) {
                        if (msg && "isSetUpForUrl" in msg) {
                            return Promise.resolve({
                                isSetUp: window.__popupState.isSetUp,
                                url: window.__popupState.domain,
                                timeSaved: window.__popupState.isSetUp ? window.__popupState.timeSaved : null,
                            });
                        }
                        if (msg && "addWebsite" in msg) {
                            window.__popupState.isSetUp = true;
                            return Promise.resolve({ websiteAdded: true });
                        }
                        if (msg && "openOneSec" in msg) {
                            return Promise.resolve({ deepLink: "onesec://safari-intervene?url=https%3A%2F%2Finstagram.com" });
                        }
                        return Promise.resolve({});
                    },
                },
            };
        });

        await popupPage.goto(`${baseUrl}/popup.html`, { waitUntil: "domcontentloaded" });

        // Wait for initial not-setup state
        await popupPage.waitForFunction(() =>
            document.getElementById("isnotsetup").style.display === "block"
        );
        const notSetupState = await popupPage.evaluate(() => ({
            connectingDisplay: document.getElementById("connecting").style.display,
            domainTexts: Array.from(document.getElementsByClassName("domain-name")).map((el) => el.textContent),
        }));
        assert.equal(notSetupState.connectingDisplay, "none");
        assert.ok(notSetupState.domainTexts.every((t) => t === "instagram.com"));

        // Click Add Website -> transitions to #issetup + notifies active tab
        await popupPage.click("#addWebsiteButton");
        await popupPage.waitForFunction(() =>
            document.getElementById("issetup").style.display === "block"
        );
        const setupState = await popupPage.evaluate(() => ({
            isNotSetupDisplay: document.getElementById("isnotsetup").style.display,
            timeSaved: document.getElementById("time-saved").textContent,
            tabMessages: window.__popupState.tabMessages,
        }));
        assert.equal(setupState.isNotSetupDisplay, "none");
        assert.equal(setupState.timeSaved, "14m 20s");
        assert.deepEqual(setupState.tabMessages, [{ tabId: 42, msg: { websiteAdded: true } }]);

        // Click Open one sec -> opens deepLink tab
        await popupPage.click("#launch-one-sec");
        await popupPage.waitForFunction(() => window.__popupState.createdTabs.length === 1);
        const createdTab = await popupPage.evaluate(() => window.__popupState.createdTabs[0]);
        assert.match(createdTab.url, /^onesec:\/\//);

        assert.equal(popupPageErrors.length, 0, `Unexpected popup page errors: ${popupPageErrors.join("; ")}`);
        assert.equal(popupConsoleErrors.length, 0, `Unexpected popup console errors: ${popupConsoleErrors.join("; ")}`);
        console.log("PASS  popup.html + popup.js site rule creation, time-saved display, and deep link launch");
        console.log("PASS  Zero console errors and zero uncaught page errors across all E2E flows");
        await popupPage.close();
    } finally {
        await browser.close();
        server.close();
    }
}

runTests().catch((err) => {
    console.error("FAIL ", err);
    process.exit(1);
});
