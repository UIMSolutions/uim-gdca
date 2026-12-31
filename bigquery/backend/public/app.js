"use strict";

(() => {
    const body = document.body;
    const small = window.matchMedia("(max-width: 991.98px)");

    const isOpen = (name) => small.matches ? body.dataset.overlay === name : body.dataset[name] === "open";

    const syncButtons = () => {
        for (const button of document.querySelectorAll("[data-toggle]")) {
            button.setAttribute("aria-expanded", String(isOpen(button.dataset.toggle)));
        }
    };

    /** Opens or closes the sidebar "nav" or "aside". The server reads the cookie, so pages load in the same state. */
    const setSidebar = (name, open) => {
        if (small.matches) {
            body.dataset.overlay = open ? name : "";
        } else {
            body.dataset[name] = open ? "open" : "closed";
            document.cookie = `gdc_bigquery_${name}=${body.dataset[name]}; path=/; max-age=31536000; SameSite=Lax`;
        }
        syncButtons();
    };

    const filterRows = (input) => {
        const needle = input.value.trim().toLocaleLowerCase();
        for (const row of document.querySelectorAll(`${input.dataset.filter} > tr`)) {
            row.hidden = !row.textContent.toLocaleLowerCase().includes(needle);
        }
    };

    /** The server sends UTC; show the time zone and format of the reader. */
    const showLocalTimes = (root) => {
        for (const element of root.querySelectorAll("time[datetime]")) {
            const time = new Date(element.dateTime);
            if (!Number.isNaN(time.getTime())) {
                // Browsers without data for a language use their default.
                element.textContent = time.toLocaleString(document.documentElement.lang,
                    { dateStyle: "medium", timeStyle: "short" });
            }
        }
    };

    document.addEventListener("click", (event) => {
        const toggle = event.target.closest("[data-toggle]");
        const show = event.target.closest("[data-show]");
        const clear = event.target.closest("[data-clear]");
        if (toggle) {
            setSidebar(toggle.dataset.toggle, !isOpen(toggle.dataset.toggle));
        } else if (show) {
            setSidebar(show.dataset.show, true);
            document.getElementById("notifications").scrollIntoView({ block: "nearest" });
        } else if (clear) {
            document.querySelector(clear.dataset.clear).replaceChildren();
        } else if (body.dataset.overlay && !event.target.closest(".app-nav, .app-aside")) {
            setSidebar(body.dataset.overlay, false);
        }
    });

    document.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && body.dataset.overlay) {
            setSidebar(body.dataset.overlay, false);
        }
    });

    document.addEventListener("input", (event) => {
        if (event.target.matches("[data-filter]")) {
            filterRows(event.target);
        }
    });

    document.addEventListener("change", (event) => {
        if (event.target.matches("[data-autosubmit]")) {
            event.target.form.submit();
        }
    });

    document.addEventListener("htmx:beforeSwap", (event) => {
        // A message from an earlier attempt no longer applies.
        if (event.detail.target.id !== "alert" && event.detail.target.closest("#content")) {
            document.getElementById("alert")?.replaceChildren();
        }
    });

    document.addEventListener("htmx:afterSwap", (event) => {
        const target = event.detail.target;
        showLocalTimes(target);
        if (target.id === "editor") {
            target.querySelector("input:not([type=hidden])")?.focus();
        } else if (target.id === "alert" || target.id === "content") {
            window.scrollTo({ top: 0 });
        }
    });

    // The message about a change has been shown; it must not return when the page is loaded again.
    if (/^\?(saved|passwordChanged)=1$/.test(location.search)) {
        history.replaceState(history.state, "", location.pathname);
    }

    small.addEventListener("change", syncButtons);
    syncButtons();
    showLocalTimes(document);
})();
