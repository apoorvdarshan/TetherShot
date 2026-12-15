import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import vm from "node:vm";

const source = await readFile(new URL("../assets/app.js", import.meta.url), "utf8");
const VISITS_URL = "https://visits.apoorvdarshan.com/v1/tethershot";

const reply = (body, ok = true) => ({ ok, json: async () => body });

// Runs assets/app.js on a bare page whose footer has a visitor count. fetch is a stub,
// so the live counter is never called.
async function loadPage({
  url = "https://tethershot.apoorvdarshan.com/",
  visitDay,
  storageBlocked = false,
  response = reply({ site: "tethershot", visits: 1234 }),
  hasCounter = true,
} = {}) {
  const counter = { textContent: "", hidden: true };
  const requests = [];
  const storage = new Map(visitDay ? [["visit-day", visitDay]] : []);
  const { protocol, hostname } = new URL(url);
  const page = {
    location: { protocol, hostname },
    document: {
      querySelector: () => null,
      querySelectorAll: (selector) => (selector === "[data-visits]" && hasCounter ? [counter] : []),
    },
    matchMedia: () => ({ matches: true }),
    localStorage: {
      getItem(key) {
        if (storageBlocked) throw new Error("storage blocked");
        return storage.get(key) ?? null;
      },
      setItem(key, value) {
        if (storageBlocked) throw new Error("storage blocked");
        storage.set(key, value);
      },
    },
    fetch: async (resource, options) => {
      requests.push({ resource, method: options.method });
      if (response instanceof Error) throw response;
      return response;
    },
  };
  page.window = page;
  vm.runInNewContext(source, page);
  await new Promise((resolve) => setImmediate(resolve));
  return { counter, requests, visitDay: storage.get("visit-day") };
}

const today = () => new Date().toISOString().slice(0, 10);

test("the first load of the day counts one visit and shows the total", async () => {
  const page = await loadPage({ visitDay: "2026-01-01" });

  assert.deepEqual(page.requests, [{ resource: VISITS_URL, method: "POST" }]);
  assert.equal(page.counter.textContent, "1,234 visitors");
  assert.equal(page.counter.hidden, false);
  assert.equal(page.visitDay, today());
});

test("later loads that day, or with storage blocked, only read the count", async () => {
  const counted = await loadPage({ visitDay: today(), response: reply({ site: "tethershot", visits: 1 }) });
  const blocked = await loadPage({ storageBlocked: true });

  assert.deepEqual(counted.requests, [{ resource: VISITS_URL, method: "GET" }]);
  assert.equal(counted.counter.textContent, "1 visitor");
  assert.deepEqual(blocked.requests, [{ resource: VISITS_URL, method: "GET" }]);
  assert.equal(blocked.counter.textContent, "1,234 visitors");
});

test("the count stays hidden until a real number arrives", async () => {
  for (const response of [
    reply({ error: "unknown site" }, false),
    reply({ site: "tethershot", visits: 0 }),
    reply({ site: "tethershot", visits: "12" }),
    new Error("offline"),
  ]) {
    const page = await loadPage({ response });

    assert.equal(page.counter.hidden, true);
    assert.equal(page.counter.textContent, "");
    assert.equal(page.visitDay, undefined);
  }
});

test("local previews and pages without a footer count never call the counter", async () => {
  assert.deepEqual((await loadPage({ url: "https://localhost:8787/" })).requests, []);
  assert.deepEqual((await loadPage({ url: "http://tethershot.apoorvdarshan.com/" })).requests, []);
  assert.deepEqual((await loadPage({ hasCounter: false })).requests, []);
});
