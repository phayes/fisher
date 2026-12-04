(() => {
    "use strict";

    // The book has a single light theme. Forget any theme a reader picked
    // before the picker was removed, so later pages load in the light theme.
    try {
        localStorage.removeItem("mdbook-theme");
    } catch {
        // Storage can be unavailable, for example in private browsing.
    }

    async function copyName(name) {
        if (navigator.clipboard?.writeText) {
            try {
                await navigator.clipboard.writeText(name);
                return;
            } catch {
                // Older browsers and local previews may require the legacy API.
            }
        }
        const previousFocus = document.activeElement;
        const field = document.createElement("textarea");
        field.value = name;
        field.className = "nibe-copy-field";
        field.setAttribute("readonly", "");
        document.body.append(field);
        try {
            field.select();
            if (!document.execCommand("copy")) throw new Error("Clipboard unavailable");
        } finally {
            field.remove();
            previousFocus?.focus({ preventScroll: true });
        }
    }

    function initializeCopyButtons() {
        document.querySelectorAll(".nibe-variant[data-qualified-name]").forEach(panel => {
            const heading = panel.querySelector("h4");
            if (!heading || heading.querySelector(".nibe-copy-name")) return;
            const name = panel.dataset.qualifiedName;
            const button = document.createElement("button");
            button.type = "button";
            button.className = "nibe-copy-name";
            button.title = `Copy ${name}`;
            button.setAttribute("aria-label", button.title);
            button.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M10 13a5 5 0 0 0 7 0l3-3a5 5 0 0 0-7-7l-2 2M14 11a5 5 0 0 0-7 0l-3 3a5 5 0 0 0 7 7l2-2"/></svg>';
            const status = document.createElement("span");
            status.className = "nibe-copy-status";
            status.setAttribute("role", "status");
            let reset;
            button.addEventListener("click", async () => {
                clearTimeout(reset);
                status.textContent = "";
                try {
                    await copyName(name);
                    status.textContent = "Copied!";
                } catch {
                    status.textContent = `Copy unavailable: ${name}`;
                }
                reset = setTimeout(() => { status.textContent = ""; }, 5000);
            });
            // Keep the copy action separate from mdBook's heading permalink.
            heading.append(button, status);
        });
    }

    // Open Wikipedia links in a new tab so readers keep their place in the book.
    function initializeExternalLinks() {
        document.querySelectorAll("a[href]").forEach(link => {
            if (!/(^|\.)wikipedia\.org$/.test(link.hostname)) return;
            link.target = "_blank";
            link.rel = "noopener noreferrer";
        });
    }

    const MATHJAX_URL = "https://cdn.jsdelivr.net/npm/mathjax@3.2.2/es5/tex-chtml.js";

    // Typeset math written in GitHub's syntax: $`...`$ for inline math and a
    // ```math fenced block for display math. Pages without math load nothing.
    function initializeMath() {
        const elements = [];

        // Inline math is a code span with a "$" directly on each side.
        document.querySelectorAll("main code").forEach(code => {
            if (code.parentElement.tagName === "PRE") return;
            const before = code.previousSibling;
            const after = code.nextSibling;
            if (before?.nodeType !== Node.TEXT_NODE || !before.data.endsWith("$")) return;
            if (after?.nodeType !== Node.TEXT_NODE || !after.data.startsWith("$")) return;
            before.data = before.data.slice(0, -1);
            after.data = after.data.slice(1);
            const math = document.createElement("span");
            math.className = "nibe-math";
            math.textContent = `\\(${code.textContent}\\)`;
            code.replaceWith(math);
            elements.push(math);
        });

        // Display math is a fenced code block tagged "math".
        document.querySelectorAll("main pre > code.language-math").forEach(code => {
            const math = document.createElement("div");
            math.className = "nibe-math nibe-math-display";
            math.textContent = `\\[${code.textContent}\\]`;
            code.parentElement.replaceWith(math);
            elements.push(math);
        });
        if (elements.length === 0) return;

        // Load MathJax and typeset only the elements created above.
        window.MathJax = {
            tex: { inlineMath: [["\\(", "\\)"]], displayMath: [["\\[", "\\]"]] },
            startup: {
                typeset: false,
                ready() {
                    window.MathJax.startup.defaultReady();
                    window.MathJax.typesetPromise(elements);
                },
            },
        };
        const script = document.createElement("script");
        script.src = MATHJAX_URL;
        script.async = true;
        document.head.append(script);
    }

    function initialize() {
        initializeExternalLinks();
        initializeMath();

        // The printable book should always contain every specialization.
        if (window.location.pathname.endsWith("/print.html")) return;

        initializeCopyButtons();

        const selectors = [];
        document.querySelectorAll('.nibe-variants[data-axes="type"]').forEach((family, familyIndex) => {
            if (family.classList.contains("nibe-tabs-ready")) return;
            const panels = Array.from(family.children).filter(child => child.classList.contains("nibe-variant"));
            const types = panels.map(panel => panel.dataset.type);
            // Leave malformed or singleton families readable without controls.
            if (panels.length < 2 || types.some(type => !type) || new Set(types).size !== types.length) return;

            const row = document.createElement("div");
            row.className = "nibe-type-controls";
            const label = document.createElement("span");
            label.className = "nibe-type-label";
            label.textContent = "Type";
            row.append(label);
            const list = document.createElement("div");
            list.className = "nibe-type-tabs";
            list.setAttribute("role", "tablist");
            list.setAttribute("aria-label", `${family.dataset.family} type`);
            row.append(list);

            const tabs = panels.map((panel, index) => {
                const tab = document.createElement("button");
                tab.type = "button";
                tab.textContent = types[index];
                tab.id = `nibe-tab-${familyIndex}-${index}`;
                panel.id ||= `nibe-panel-${familyIndex}-${index}`;
                tab.setAttribute("role", "tab");
                tab.setAttribute("aria-controls", panel.id);
                panel.setAttribute("role", "tabpanel");
                panel.setAttribute("aria-labelledby", tab.id);
                panel.tabIndex = 0;
                list.append(tab);
                return tab;
            });

            function select(index, focus = false) {
                panels.forEach((panel, i) => {
                    const selected = i === index;
                    panel.dataset.active = String(selected);
                    tabs[i].setAttribute("aria-selected", String(selected));
                    tabs[i].tabIndex = selected ? 0 : -1;
                });
                if (focus) tabs[index].focus();
            }

            tabs.forEach((tab, index) => {
                tab.addEventListener("click", () => select(index));
                tab.addEventListener("keydown", event => {
                    let next;
                    switch (event.key) {
                        case "ArrowRight": next = (index + 1) % tabs.length; break;
                        case "ArrowLeft": next = (index + tabs.length - 1) % tabs.length; break;
                        case "Home": next = 0; break;
                        case "End": next = tabs.length - 1; break;
                        default: return;
                    }
                    event.preventDefault();
                    // Keep mdBook's page-navigation shortcuts from handling tab arrows.
                    event.stopPropagation();
                    select(next, true);
                });
            });

            select(0);
            family.prepend(row);
            // CSS hides variants only after all controls and handlers exist.
            family.classList.add("nibe-tabs-ready");
            selectors.push({ panels, select });
        });

        function revealHash() {
            let id;
            try {
                id = decodeURIComponent(window.location.hash.slice(1));
            } catch {
                return;
            }
            if (!id) return;
            const target = document.getElementById(id);
            if (!target) return;
            for (const { panels, select } of selectors) {
                const index = panels.findIndex(panel => panel === target || panel.contains(target));
                if (index !== -1) {
                    select(index);
                    target.scrollIntoView();
                    break;
                }
            }
        }
        revealHash();
        window.addEventListener("hashchange", revealHash);
    }

    if (document.readyState === "loading") {
        document.addEventListener("DOMContentLoaded", initialize, { once: true });
    } else {
        initialize();
    }
})();
