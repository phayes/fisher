(() => {
    "use strict";

    function initialize() {
        // The printable book should always contain every specialization.
        if (window.location.pathname.endsWith("/print.html")) return;

        const selectors = [];
        document.querySelectorAll('.fisher-variants[data-axes="type"]').forEach((family, familyIndex) => {
            if (family.classList.contains("fisher-tabs-ready")) return;
            const panels = Array.from(family.children).filter(child => child.classList.contains("fisher-variant"));
            const types = panels.map(panel => panel.dataset.type);
            // Leave malformed or singleton families readable without controls.
            if (panels.length < 2 || types.some(type => !type) || new Set(types).size !== types.length) return;

            const row = document.createElement("div");
            row.className = "fisher-type-controls";
            const label = document.createElement("span");
            label.className = "fisher-type-label";
            label.textContent = "Type";
            row.append(label);
            const list = document.createElement("div");
            list.className = "fisher-type-tabs";
            list.setAttribute("role", "tablist");
            list.setAttribute("aria-label", `${family.dataset.family} type`);
            row.append(list);

            const tabs = panels.map((panel, index) => {
                const tab = document.createElement("button");
                tab.type = "button";
                tab.textContent = types[index];
                tab.id = `fisher-tab-${familyIndex}-${index}`;
                panel.id ||= `fisher-panel-${familyIndex}-${index}`;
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
            family.classList.add("fisher-tabs-ready");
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
