// Novellunar as a "chapter" surface: next/previous chapter, contents, the
// chapter text, and the shared reading style (bus/mod-runtime.js, vibeos.chapter).
const slug = () => (location.pathname.match(/\/novel\/([^/]+)/) || [])[1];
vibeos.chapter({
  when: () => /\/novel\/[^/]+\/chapter\//.test(location.pathname),
  content: "article > div.text-gray-800",
  chapter: "article h1, div.max-w-\\[980px\\] > h1",
  series: () => slug() ? slug().replace(/-/g, " ").replace(/\b\w/g, c => c.toUpperCase()) : null,
  toc: () => document.querySelector(`a[href$="/novel/${slug()}"]`),
});

// The site has a dark theme of its own (Tailwind's class on <html>), but
// sets "light" back after loading: keep it dark.
const html = document.documentElement;
const dark = () => { if (html.classList.contains("light")) html.classList.replace("light", "dark"); };
const watch = new MutationObserver(dark);
dark();
watch.observe(html, { attributes: true, attributeFilter: ["class"] });
vibeos.onCleanup(() => { watch.disconnect(); html.classList.replace("dark", "light"); });
