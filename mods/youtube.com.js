// YouTube as a "video" surface (shell/bus/kinds.json): play/pause, seek,
// next, and what's playing, for the wheel's Page layer, the app menu and `vibe`.
const video = () => document.querySelector("video.html5-main-video, video");
const need = () => { const v = video(); if (!v) throw new Error("no video on this page"); return v; };

vibeos.adapter({
  kind: "video",
  actions: {
    play() { const v = need(); v.paused ? v.play() : v.pause(); return v.paused ? "paused" : "playing"; },
    seek({ by = 10 } = {}) { const v = need(); v.currentTime = Math.max(0, v.currentTime + by); return Math.round(v.currentTime); },
    back() { const v = need(); v.currentTime = Math.max(0, v.currentTime - 10); return Math.round(v.currentTime); },
    next() {
      const b = document.querySelector(".ytp-next-button");
      if (!b) throw new Error("no next button");
      b.click();
    },
    captions() { document.querySelector(".ytp-subtitles-button")?.click(); },
    theater() {
      const b = document.querySelector(".ytp-size-button");
      if (!b) throw new Error("no theater button on this page");
      b.click();
      return document.querySelector("ytd-watch-flexy")?.hasAttribute("theater") ? "theater" : "default";
    },
  },
  record() {
    const v = video();
    return {
      title: document.querySelector("h1.ytd-watch-metadata, #title h1")?.textContent.trim() || document.title,
      channel: document.querySelector("#owner #channel-name a, ytd-channel-name a")?.textContent.trim() || null,
      time: v ? Math.round(v.currentTime) : null,
      duration: v && isFinite(v.duration) ? Math.round(v.duration) : null,
      paused: v ? v.paused : null,
    };
  },
});
