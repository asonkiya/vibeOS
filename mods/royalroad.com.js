// Royal Road as a "chapter" surface (bus/mod-runtime.js, vibeos.chapter).
vibeos.chapter({
  when: () => /\/fiction\/\d+\/[^/]+\/chapter\//.test(location.pathname),
  content: ".chapter-content",
  chapter: "h1.font-white",
  series: "h2.font-white",
  toc: () => [...document.querySelectorAll("a.btn")].find(a => /fiction index/i.test(a.innerText)),
});
