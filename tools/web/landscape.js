// Inline in the exported index.html. Only one document ever starts Godot.
(() => {
    // Phones and tablets may report a fine primary pointer when a mouse
    // or trackpad is paired. Their touchscreen still needs the rotated
    // coordinate system, including iPad's desktop browser identity.
    const touch = navigator.maxTouchPoints > 0 && (
        matchMedia("(pointer: coarse), (any-pointer: coarse)").matches ||
        /Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent) ||
        (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1) ||
        navigator.userAgentData?.mobile === true
    );
    // The visual viewport can shrink for the keyboard without a rotation.
    const portrait = view => view.innerHeight > view.innerWidth;
    if (!touch || window !== window.top) {
        const shell = window.frameElement?.id === "slimmy-landscape";
        const view = shell ? window.parent : window;
        // Check the live orientation on each sample. A queued resize event
        // can arrive after screen.orientation.angle has already changed.
        window.SlimmyMotion = createMotionBridge(view, () => shell && portrait(view) ? 90 : 0);
        // Dynamically inserted scripts can run out of order. Wait for Engine.
        const template = document.getElementById("game-loader");
        const content = document.importNode(template.content, true);
        const [loader, startup] = content.querySelectorAll("script");
        startup.remove();
        loader.onload = () => document.body.append(startup);
        template.replaceWith(content);
        return;
    }

    // Rotating a browsing context lets the browser transform touches into the
    // game's coordinates. Keep it alive across rotations and keyboard changes.
    const frame = document.createElement("iframe");
    frame.id = "slimmy-landscape";
    const url = new URL(location.href);
    url.searchParams.set("game", "1");
    frame.src = url.href;
    frame.title = document.title;
    frame.style.cssText = "position:fixed;border:0;transform-origin:0 0";
    document.body.replaceChildren(frame);
    document.body.style.padding = "env(safe-area-inset-top) env(safe-area-inset-right) " +
        "env(safe-area-inset-bottom) env(safe-area-inset-left)";

    const padding = getComputedStyle(document.body);
    const viewport = window.visualViewport;
    function fit() {
        const left = parseFloat(padding.paddingLeft);
        const top = parseFloat(padding.paddingTop);
        const width = (viewport?.width || innerWidth) - left - parseFloat(padding.paddingRight);
        const height = (viewport?.height || innerHeight) - top - parseFloat(padding.paddingBottom);
        const rotated = portrait(window);
        frame.style.left = (left + (viewport?.offsetLeft || 0)) + "px";
        frame.style.top = (top + (viewport?.offsetTop || 0)) + "px";
        frame.style.width = (rotated ? height : width) + "px";
        frame.style.height = (rotated ? width : height) + "px";
        frame.style.transform = rotated ? "rotate(90deg) translateY(-100%)" : "none";
    }
    fit();
    window.addEventListener("resize", fit);
    viewport?.addEventListener("resize", fit);
    viewport?.addEventListener("scroll", fit);
})();
