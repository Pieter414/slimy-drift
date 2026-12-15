// Exercise the actual inline bridge without a browser or third-party packages.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { runInNewContext } from "node:vm";

const script = readFileSync(new URL("../tools/web/motion.js", import.meta.url), "utf8");
const landscape = readFileSync(new URL("../tools/web/landscape.js", import.meta.url), "utf8");

test("a tablet with a trackpad retains landscape and safe touch coordinates", () => {
    for (const platform of ["MacIntel", "Android"]) {
        const view = Object.assign(new EventTarget(), { innerWidth: 390, innerHeight: 844 });
        view.top = view;
        view.visualViewport = Object.assign(new EventTarget(), { width: 390, height: 844 });
        let frame;
        const body = { style: {}, replaceChildren(child) { frame = child; } };
        runInNewContext(landscape, {
            URL, window: view, location: { href: "https://example.test/game?invite=ABCDEF" },
            navigator: { maxTouchPoints: 5, platform, userAgent: platform === "MacIntel" ? "Macintosh" : platform },
            matchMedia: () => ({ matches: false }),
            document: { body, title: "Drift", createElement: () => ({ style: {} }) },
            getComputedStyle: () => ({
                paddingTop: "33px", paddingBottom: "11px", paddingLeft: "5px", paddingRight: "5px",
            }),
        });
        assert.equal(frame.id, "slimmy-landscape");
        assert.equal(new URL(frame.src).searchParams.get("invite"), "ABCDEF");
        assert.equal(frame.style.width, "800px");
        assert.equal(frame.style.height, "380px");
        assert.equal(frame.style.left, "5px");
        assert.equal(frame.style.top, "33px");
        assert.match(frame.style.transform, /rotate\(90deg\)/);
        // A soft keyboard shrinks only the visual viewport.
        view.visualViewport.height = 320;
        view.visualViewport.dispatchEvent(new Event("resize"));
        assert.match(frame.style.transform, /rotate\(90deg\)/);
        view.innerWidth = view.visualViewport.width = 844;
        view.innerHeight = view.visualViewport.height = 390;
        view.dispatchEvent(new Event("resize"));
        assert.equal(frame.style.transform, "none");
        assert.equal(frame.style.width, "834px");
        assert.equal(frame.style.height, "346px");
    }
});

function phone({ ios = false, allowed = true, requestPermission } = {}) {
    const view = new EventTarget();
    view.isSecureContext = true;
    view.screen = { orientation: { angle: 0 } };
    view.document = { permissionsPolicy: { allowsFeature: () => allowed } };
    view.DeviceMotionEvent = { requestPermission };
    let now = 0;
    let frameAngle = 0;
    const connect = runInNewContext(script + "\ncreateMotionBridge", {
        window: view,
        performance: { now: () => now },
        navigator: { userAgent: ios ? "iPhone" : "Android", userActivation: { isActive: true } },
    });
    const sensor = connect(view, () => frameAngle);
    return {
        sensor,
        advance(ms) { now += ms; },
        rotate(screen, frame) {
            view.screen.orientation.angle = screen;
            frameAngle = frame;
        },
        sample(x, y, z, alpha = 0, beta = 0, gamma = 0) {
            view.dispatchEvent(Object.assign(new Event("devicemotion"), {
                accelerationIncludingGravity: { x, y, z },
                rotationRate: { alpha, beta, gamma },
            }));
        },
    };
}

test("right tilt stays positive across the phone frame and both landscape orientations", () => {
    for (const ios of [false, true]) {
        const p = phone({ ios });
        const s = p.sensor;
        const sign = ios ? -1 : 1;
        s.start();
        for (const [screen, frame, direction] of [[0, 90, 1], [90, 0, 1], [270, 0, -1]]) {
            p.rotate(screen, frame);
            p.sample(9 * sign * direction, 3 * sign * direction, 2 * sign, 90 * direction, 0, -45);
            assert.deepEqual([s.state, s.x, s.y, s.z], ["active", 3, -9, -2]);
            assert.equal(s.pitch_rate, Math.PI / 2);
            assert.equal(s.roll_rate, -Math.PI / 4);
        }
        p.advance(500);
        assert.deepEqual([s.state, s.x, s.roll_rate], ["waiting", 0, 0]);
        p.advance(2500);
        assert.equal(s.state, "unsupported");
        p.sample(8, 2, 0);
        assert.equal(s.state, "active");
        s.stop();
        p.sample(9, 1, 0);
        assert.deepEqual([s.state, s.x], ["idle", 0]);
    }
});

test("permission requires an explicit request and a late grant cannot reactivate a stopped sensor", async () => {
    const blocked = phone({ allowed: false });
    blocked.sensor.start();
    assert.equal(blocked.sensor.state, "unsupported");
    let resolve;
    let requests = 0;
    const { sensor } = phone({ requestPermission() {
        requests++;
        return new Promise(done => { resolve = done; });
    } });
    sensor.start();
    assert.equal(sensor.state, "permission");
    assert.equal(requests, 0);
    sensor.request();
    sensor.request();
    assert.equal(requests, 1);
    resolve("denied");
    await new Promise(setImmediate);
    assert.equal(sensor.state, "denied");
    sensor.request();
    sensor.stop();
    resolve("granted");
    await new Promise(setImmediate);
    assert.equal(sensor.state, "idle");
    sensor.start();
    assert.equal(sensor.state, "permission");
    sensor.request();
    resolve("granted");
    await new Promise(setImmediate);
    assert.equal(sensor.state, "waiting");
});
