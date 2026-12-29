import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";
import { PlaywrightAgent } from "@midscene/web/playwright";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "..");
const DOCS = path.join(ROOT, "docs");
const ENGINE = path.join(DOCS, "engine", "mooneval.js");
const CACHE_DIR = path.join(HERE, "cache");
const ORIGIN = "http://moonstack.local";

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
  ".json": "application/json; charset=utf-8",
  ".txt": "text/plain; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
};

function ensureEngine() {
  if (fs.existsSync(ENGINE) && fs.statSync(ENGINE).size > 0) return;
  execFileSync("moon", ["build", "--target", "js", "--release", "src/examples/browser"], {
    cwd: ROOT,
    stdio: "inherit",
  });
  fs.mkdirSync(path.dirname(ENGINE), { recursive: true });
  fs.copyFileSync(
    path.join(ROOT, "_build", "js", "release", "build", "examples", "browser", "browser.js"),
    ENGINE
  );
}

async function mountStaticDocs(page) {
  await page.route(`${ORIGIN}/**`, async (route) => {
    const u = new URL(route.request().url());
    let rel = decodeURIComponent(u.pathname);
    if (rel === "/") rel = "/index.html";
    const full = path.resolve(DOCS, "." + rel);
    if (!full.startsWith(DOCS) || !fs.existsSync(full) || fs.statSync(full).isDirectory()) {
      await route.fulfill({ status: 404, body: "Not found" });
      return;
    }
    const ext = path.extname(full).toLowerCase();
    await route.fulfill({
      status: 200,
      contentType: MIME[ext] || "application/octet-stream",
      body: fs.readFileSync(full),
    });
  });
}

test("black-box user explores folios, adjusts alpha vernier, operates bench, toggles theme, and checks mobile", async ({ page }) => {
  ensureEngine();
  fs.mkdirSync(CACHE_DIR, { recursive: true });
  await mountStaticDocs(page);

  const errors = [];
  page.on("pageerror", (e) => errors.push(`pageerror: ${e.message}`));
  page.on("console", (m) => {
    if (m.type() === "error") errors.push(`console.error: ${m.text()}`);
  });

  await page.goto(`${ORIGIN}/index.html`);
  await page.waitForLoadState("networkidle");
  await page.waitForSelector("#i-delta");
  await expect(page.locator("#i-delta")).not.toHaveText("—");

  // All three folios render visibly at opacity: 1 immediately.
  const opacities = await page.evaluate(() => {
    const f1 = document.querySelector(".f1 .inner");
    const f2 = document.querySelector(".f2");
    const f3 = document.querySelector("#folio-3 .inner");
    const row = document.querySelector("#folio-3 .index-row");
    return [f1, f2, f3, row].map((el) => Number(getComputedStyle(el).opacity));
  });
  expect(opacities).toEqual([1, 1, 1, 1]);

  // Passive scrolling must not mutate alpha.
  const alphaBeforeScroll = await page.locator("#i-alpha-val").textContent();
  await page.evaluate(() => window.scrollTo(0, document.body.scrollHeight));
  await page.waitForTimeout(250);
  const alphaAfterScroll = await page.locator("#i-alpha-val").textContent();
  expect(alphaBeforeScroll).toBe("0.050");
  expect(alphaAfterScroll).toBe("0.050");

  // Select a stricter alpha via the vernier preset and verify CI widens.
  const hwBefore = await page.locator("#i-hw").textContent();
  const hasKey = Boolean(process.env.MIDSCENE_MODEL_API_KEY);
  const agent = new PlaywrightAgent(page, {
    cache: {
      id: "mooneval-site",
      cacheDir: CACHE_DIR,
      strategy: hasKey ? "read-write" : "read-only",
    },
    generateReport: false,
    autoPrintReportMsg: false,
  });

  await page.evaluate(() => document.querySelector(".f2").scrollIntoView({ behavior: "instant" }));
  await page.waitForTimeout(200);

  await page.getByRole("button", { name: "0.001", exact: true }).click();
  await page.waitForTimeout(150);
  expect(await page.locator("#i-alpha-val").textContent()).toBe("0.001");
  const hwAfter = await page.locator("#i-hw").textContent();
  expect(hwAfter).not.toBe(hwBefore);

  // Navigate to the live browser bench purely via the visible nav link.
  if (hasKey) {
    await agent.aiAct("Click the Bench navigation link");
  } else {
    await page.getByRole("link", { name: "Bench" }).click();
  }
  await page.waitForURL("**/bench.html");
  await page.waitForLoadState("networkidle");
  await page.waitForSelector("#bench-status-text");
  await expect(page.locator("#bench-status-text")).toContainText("6 of 6 patches on");

  // Toggle all patches off and back on, verifying status and verdict update.
  await page.getByRole("button", { name: "All patches off" }).click();
  await expect(page.locator("#bench-status-text")).toContainText("0 of 6 patches on");

  await page.getByRole("button", { name: "All patches on" }).click();
  await expect(page.locator("#bench-status-text")).toContainText("6 of 6 patches on");

  // Toggle one individual patch switch and verify count updates.
  await page.locator("#case-list label.toggle").first().click();
  await expect(page.locator("#bench-status-text")).toContainText("5 of 6 patches on");

  // Toggle Day / Night theme and verify data-effective flips cleanly.
  const initialTheme = await page.evaluate(() => document.documentElement.dataset.effective);
  await page.locator("#theme-toggle").click();
  const nextTheme = await page.evaluate(() => document.documentElement.dataset.effective);
  expect(nextTheme).not.toBe(initialTheme);

  // Verify bench alpha strictness slider updates displayed alpha.
  await page.locator("#bench-alpha").fill("69.7");
  await page.locator("#bench-alpha").dispatchEvent("input");
  const benchAlpha = await page.locator("#bench-alpha-val").textContent();
  expect(Number(benchAlpha)).toBeLessThan(0.005);

  if (hasKey) {
    await agent.aiAssert("The bench page shows live paired statistics with 5 of 6 patches on and no visible error banner");
  }

  // Mobile 390px horizontal overflow check on both index and bench.
  await page.setViewportSize({ width: 390, height: 844 });
  for (const pagePath of ["/index.html", "/bench.html"]) {
    await page.goto(`${ORIGIN}${pagePath}`);
    await page.waitForLoadState("networkidle");
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1);
    expect(overflow, `horizontal overflow on ${pagePath} at 390px`).toBe(false);
  }

  expect(errors).toEqual([]);
});
