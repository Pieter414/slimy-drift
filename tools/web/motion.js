// Created only in the game document. Keep permission and sensor access in
// the same-origin outer window, and listen for taps where the canvas lives.
function createMotionBridge(source, frameAngle) {
    const Motion = source.DeviceMotionEvent;
    const policy = source.document.permissionsPolicy || source.document.featurePolicy;
    const supported = window.isSecureContext && Motion && (!policy?.allowsFeature ||
        (policy.allowsFeature("accelerometer") && policy.allowsFeature("gyroscope")));
    // iOS WebKit forwards Core Motion gravity directly, including on iPads
    // identifying as a Mac. Android reports acceleration opposing gravity.
    const ios = /iPad|iPhone|iPod/.test(navigator.userAgent) ||
        (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
    const sign = ios ? 1 : -1;
    const gestures = ["touchend", "click", "keydown"];
    let granted = typeof Motion?.requestPermission !== "function";
    let phase = "idle";
    let pending = false;
    let generation = 0;
    let started = 0;
    let received = -Infinity;
    let x = 0, y = 0, z = 0, roll = 0, pitch = 0;

    function state() {
        if (phase !== "waiting") return phase;
        const now = performance.now();
        if (now - received < 450) return "active";
        return now - Math.max(started, received) < 2500 ? "waiting" : "unsupported";
    }

    function radians(value) {
        return Number.isFinite(value) ? value * (Math.PI / 180) : 0;
    }

    function read(event) {
        const a = event.accelerationIncludingGravity;
        if (!a || ![a.x, a.y, a.z].every(Number.isFinite) || Math.hypot(a.x, a.y, a.z) < 0.1) return;

        // Device axes stay fixed when the screen or our mobile frame rotates.
        const angle = source.screen.orientation?.angle ?? source.orientation ?? 0;
        const turn = radians(angle + frameAngle());
        const c = Math.round(Math.cos(turn));
        const s = Math.round(Math.sin(turn));
        x = sign * (c * a.x - s * a.y);
        y = sign * (s * a.x + c * a.y);
        z = sign * a.z;
        // DeviceMotion implementations report raw X/Y/Z rates as alpha,
        // beta and gamma respectively. Only X/Y change with screen rotation.
        const rate = event.rotationRate;
        pitch = s * radians(rate?.alpha) + c * radians(rate?.beta);
        roll = radians(rate?.gamma);
        received = performance.now();
    }

    function listen() {
        phase = "waiting";
        started = performance.now();
        source.addEventListener("devicemotion", read);
    }

    function start() {
        if (phase !== "idle") return;
        if (!supported) {
            phase = "unsupported";
            return;
        }
        window.addEventListener("pagehide", onHide);
        if (!granted) phase = "permission";
        else listen();
    }

    function onHide(event) {
        if (!event.persisted) stop();
    }

    function arm() {
        for (const name of gestures) window.addEventListener(name, ask, true);
    }

    function disarm() {
        for (const name of gestures) window.removeEventListener(name, ask, true);
    }

    async function ask(event) {
        if (event && !event.isTrusted) return;
        disarm();
        const attempt = ++generation;
        pending = true;
        try {
            const result = await Motion.requestPermission();
            if (attempt !== generation) return;
            granted = result === "granted";
            if (granted) listen();
            else phase = "denied";
        } catch (error) {
            if (attempt !== generation) return;
            // Older Safari can require a synchronous call in a gesture handler.
            if (!event && error?.name === "NotAllowedError") arm();
            else phase = "denied";
        } finally {
            if (attempt === generation) pending = false;
        }
    }

    function request() {
        start();
        if (!supported || granted || pending) return;
        phase = "permission";
        // Godot can process the enable tap after user activation has expired.
        if (navigator.userActivation?.isActive === false) arm();
        else ask();
    }

    function stop() {
        ++generation; // Ignore a permission dialog that resolves after disabling.
        pending = false;
        disarm();
        window.removeEventListener("pagehide", onHide);
        source.removeEventListener("devicemotion", read);
        received = -Infinity;
        phase = "idle";
    }

    return Object.freeze({
        start, request, stop,
        get state() { return state(); },
        get x() { return state() === "active" ? x : 0; },
        get y() { return state() === "active" ? y : 0; },
        get z() { return state() === "active" ? z : 0; },
        get roll_rate() { return state() === "active" ? roll : 0; },
        get pitch_rate() { return state() === "active" ? pitch : 0; },
    });
}
