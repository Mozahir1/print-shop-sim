import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { canStart, createSim, isDayOver, tick, type Sim } from "./sim";
import { devEvent } from "./dev";
import { botAct, createBot } from "./bot";
import { spawnCustomer } from "./customers";
import { activeCount, todoList } from "./todo";
import { EVENTS } from "./config";
import { doTask, makeReady, runUntil, talkTo, calm } from "./testkit";
import type { JobSpec } from "./types";

// These are about the work, not how customers react: nobody balks.
let restore: () => void;
beforeEach(() => (restore = calm()));
afterEach(() => restore());

const plain = (s: Partial<JobSpec> = {}): JobSpec => ({ item: "document", originals: 1, copies: 1, color: "bw", media: "letter", duplex: false, finishing: "none", ...s });

function quiet(seed = 1): Sim {
  const sim = createSim(seed);
  sim.state.director.enabled = false;
  sim.state.printer.paperOutAt = Infinity;
  sim.state.event = null; // only what the test triggers
  return sim;
}

function closeDay(sim: Sim) {
  while (!isDayOver(sim.state)) tick(sim, 1);
}

// A customer whose order is printing right now.
function printing(sim: Sim, copies = 200) {
  const c = spawnCustomer(sim.state, sim.rng.dev, "quick_copies", { spec: plain({ copies, media: "cardstock" }), timing: "wait", needIn: 400 });
  talkTo(sim, c);
  const job = sim.state.jobs.find((j) => j.id === c.jobId)!;
  runUntil(sim, () => job.sheetsPrinted > 0);
  return { c, job };
}

describe("the day's bad luck", () => {
  it("about one a day once you know the job, sometimes none, decided by the seed alone", () => {
    let none = 0;
    for (let seed = 1; seed <= 200; seed++) {
      const e = createSim(seed, { day: 4 }).state.event;
      if (!e) none++;
      else expect(e.status).toBe("pending");
    }
    expect(none).toBeGreaterThan(10);
    expect(none).toBeLessThan(60);
  });

  it("happens during a normal day, and an attentive player handles it", () => {
    let rolled = 0;
    let fired = 0;
    for (let seed = 1; seed <= 20; seed++) {
      const sim = createSim(seed, { day: 4 });
      const bot = createBot();
      while (!isDayOver(sim.state)) {
        botAct(bot, sim.state, 1);
        tick(sim, 1);
      }
      const e = sim.state.event;
      if (!e) continue;
      rolled++;
      if (e.status === "pending") continue; // e.g. no box got packed after it was due to rip
      fired++;
      expect(["fixed", "worked_around"]).toContain(e.status); // e.g. ringing someone up by hand mid-checkout
    }
    expect(fired).toBeGreaterThan(rolled / 2);
  });

  it("eases in: none on day 1, fewer on days 2 and 3", () => {
    const count = (day: number) => Array.from({ length: 200 }, (_, i) => createSim(i + 1, { day }).state.event).filter(Boolean).length;
    expect(count(1)).toBe(0);
    expect(count(2)).toBeLessThan(count(4));
    expect(count(3)).toBeLessThan(count(4));
  });

  it("doesn't pile on: it waits while you're at the ceiling", () => {
    const sim = createSim(2);
    sim.state.event = { kind: "card_reader_down", at: 0, status: "pending", firedAt: null };
    for (let i = 0; i < 3; i++) spawnCustomer(sim.state, sim.rng.dev, "dropoff");
    sim.state.director.enabled = false;
    for (let i = 0; i < 5; i++) tick(sim, 1);
    expect(sim.state.event.status).toBe("pending");
  });

  it("you can't trigger a second one while one is going on", () => {
    const sim = quiet();
    expect(devEvent(sim, "copier_dies")).toBeNull();
    expect(devEvent(sim, "card_reader_down")).toMatch(/already/);
  });
});

describe("printer jam", () => {
  it("stalls the job until you clear it", () => {
    const sim = quiet();
    const s = sim.state;
    const { job } = printing(sim);
    expect(devEvent(sim, "printer_jam")).toBeNull();
    expect(s.printer.status).toBe("jammed");
    const at = job.sheetsPrinted;
    for (let i = 0; i < 30; i++) tick(sim, 1);
    expect(job.sheetsPrinted).toBe(at); // ignored: nothing moves
    expect(todoList(s)[0].req).toEqual({ type: "clear_jam" });
    doTask(sim, { type: "clear_jam" });
    expect(s.event!.status).toBe("fixed");
    expect(s.choices.at(-1)).toMatchObject({ type: "do", what: "event" });
    runUntil(sim, () => job.status === "printed");
  });

  it("left jammed at close: the manager hears about it", () => {
    const sim = quiet();
    printing(sim);
    devEvent(sim, "printer_jam");
    const before = sim.state.manager.heat;
    closeDay(sim);
    expect(sim.state.event!.status).toBe("ignored");
    expect(sim.state.manager.heat).toBeGreaterThanOrEqual(before + EVENTS.unhandledHeat);
  });
});

describe("self-serve copier dies", () => {
  it("fix it", () => {
    const sim = quiet();
    devEvent(sim, "copier_dies");
    expect(activeCount(sim.state)).toBe(1);
    doTask(sim, { type: "fix_copier" });
    expect(sim.state.event!.status).toBe("fixed");
    expect(activeCount(sim.state)).toBe(0);
  });

  it("or tape a sign on it", () => {
    const sim = quiet();
    devEvent(sim, "copier_dies");
    doTask(sim, { type: "out_of_order_sign" });
    expect(sim.state.event!.status).toBe("worked_around");
    expect(sim.state.copier.status).toBe("broken");
  });

  it("or ignore it: whoever needs it comes to the counter about it (a failure you see), and it's on you at close", () => {
    const sim = quiet();
    devEvent(sim, "copier_dies");
    const c = spawnCustomer(sim.state, sim.rng.dev, "self_serve_help");
    doTask(sim, { type: "talk", customerId: c.id });
    expect(c.said).toBe("The copier's dead. I need these today.");
    expect(sim.state.failures.at(-1)).toMatchObject({ kind: "copier_broken", customerId: c.id });
    doTask(sim, { type: "respond", customerId: c.id, choice: "ignore" });
    closeDay(sim);
    expect(sim.state.event!.status).toBe("ignored");
    expect(sim.state.failures.some((f) => f.kind === "left_broken")).toBe(true);
  });
});

describe("card reader down", () => {
  it("ring-ups need the manual workaround (a Don't) until you fix the reader", () => {
    const sim = quiet();
    const s = sim.state;
    const { c, job } = printing(sim, 5);
    devEvent(sim, "card_reader_down");
    makeReady(sim, job);
    expect(canStart(s, { type: "ring_up", customerId: c.id })).toMatch(/card reader/);
    expect(c.state).toBe("line"); // bagged: they come up for it
    talkTo(sim, c); // then on to ringing them up: by hand
    expect(s.choices.some((x) => x.what === "event" && x.type === "dont")).toBe(true);
    expect(c.outcome).toBe("served");
    expect(s.revenueCents).toBe(job.priceCents);
    expect(s.event!.status).toBe("worked_around");
    expect(s.choices.at(-1)).toMatchObject({ type: "dont", what: "event" });
    doTask(sim, { type: "fix_card_reader" });
    runUntil(sim, () => s.cardReader === "ok");
  });

  it("fixing it straight away is a Do: you reset it, and it restarts by itself while you get on with things", () => {
    const sim = quiet();
    const s = sim.state;
    devEvent(sim, "card_reader_down");
    doTask(sim, { type: "fix_card_reader" });
    const at = s.time;
    expect(s.cardReader).toBe("restarting");
    expect(s.workflow).toBeNull(); // a wait, not work: your hands are free
    expect(canStart(s, { type: "fix_card_reader" })).toMatch(/restarting/);
    runUntil(sim, () => s.cardReader === "ok");
    expect(s.time - at).toBe(EVENTS.restart.cardReader);
    expect(s.event!.status).toBe("fixed");
    expect(s.choices.at(-1)).toMatchObject({ type: "do", what: "event" });
  });

  it("left broken at close: heat", () => {
    const sim = quiet();
    devEvent(sim, "card_reader_down");
    closeDay(sim);
    expect(sim.state.event!.status).toBe("ignored");
    expect(sim.state.manager.heatBy.ignoring).toBeGreaterThanOrEqual(EVENTS.unhandledHeat);
  });
});

describe("box rips", () => {
  function shipper(sim: Sim) {
    const c = spawnCustomer(sim.state, sim.rng.dev, "ship");
    talkTo(sim, c);
    return c;
  }

  it("the next box you pack rips: pack it again", () => {
    const sim = quiet();
    devEvent(sim, "box_rips");
    const c = shipper(sim);
    doTask(sim, { type: "pack", packageId: c.packageId! });
    const pkg = sim.state.packages.find((p) => p.kind !== "held")!;
    expect(pkg.status).toBe("new");
    expect(sim.state.event!.status).toBe("active");
    doTask(sim, { type: "pack", packageId: pkg.id }); // taped, weighed, labeled, rung up, binned
    expect(pkg.status).toBe("binned");
    expect(sim.state.event!.status).toBe("fixed");
  });

  it("or just tape it shut this time", () => {
    const sim = quiet();
    devEvent(sim, "box_rips");
    const c = shipper(sim);
    doTask(sim, { type: "pack", packageId: c.packageId! });
    doTask(sim, { type: "tape_shut", packageId: c.packageId! });
    expect(sim.state.event!.status).toBe("worked_around");
    expect(sim.state.packages.find((p) => p.kind !== "held")!.taped).toBe(true);
  });
});

describe("Wi-Fi drops", () => {
  it("a web order is stuck until you restart the router", () => {
    const sim = quiet();
    const s = sim.state;
    devEvent(sim, "wifi_drop");
    expect(s.messages.some((m) => m.kind === "web_order")).toBe(false);
    expect(s.heldMessages).toHaveLength(1);
    expect(activeCount(s)).toBe(1); // the order is waiting on you, whether or not you can see it
    doTask(sim, { type: "restart_router" });
    expect(s.workflow).toBeNull(); // it comes back by itself: you're free meanwhile
    expect(s.wifi.restarting).toBe(true);
    runUntil(sim, () => s.messages.some((m) => m.kind === "web_order"));
    expect(s.event!.status).toBe("fixed");
    expect(s.choices.at(-1)).toMatchObject({ type: "do", what: "event" });
  });

  it("ignored: it comes back on its own, and the order arrives late", () => {
    const sim = quiet();
    const s = sim.state;
    devEvent(sim, "wifi_drop");
    const start = s.time;
    runUntil(sim, () => s.messages.some((m) => m.kind === "web_order"));
    expect(s.time - start).toBe(EVENTS.wifiOutage);
    expect(s.event!.status).toBe("ignored");
    expect(s.choices.at(-1)).toMatchObject({ type: "ignore", what: "event" });
  });
});
