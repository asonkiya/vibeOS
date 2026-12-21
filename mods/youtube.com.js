// YouTube as a "video" surface (shell/bus/kinds.json): play/pause, seek,
// chapters, speed, next, the transcript, and what's playing, for the wheel's
// Page layer, the app menu and `vibe` (`vibe do youtube.com transcript` gives
// the agent the whole video as text).
const video = () => document.querySelector("video.html5-main-video, video");
const need = () => { const v = video(); if (!v) throw new Error("no video on this page"); return v; };
const videoId = () => new URL(location.href).searchParams.get("v");
const sleep = ms => new Promise(r => setTimeout(r, ms));
const clock = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;

// Chapters come from the watch page's ytInitialData. The page is a single-page
// app, so the copy in the DOM can be a previous video's: fetch this one's.
const chapters = {};   // video id -> [{ title, start }]
async function loadChapters(id) {
  if (!id || chapters[id]) return chapters[id];
  chapters[id] = [];
  try {
    const html = await (await fetch(`/watch?v=${id}`)).text();
    const m = html.match(/ytInitialData\s*=\s*(\{.+?\});<\/script/s);
    const out = [];
    const walk = o => {
      if (!o || typeof o !== "object") return;
      if (o.chapterRenderer) {
        const c = o.chapterRenderer;
        out.push({ title: c.title?.simpleText || "", start: c.timeRangeStartMillis / 1000 });
        return;
      }
      for (const k in o) walk(o[k]);
    };
    if (m) walk(JSON.parse(m[1]));
    // ytInitialData lists them more than once (player bar, description).
    chapters[id] = out.filter((c, i) => out.findIndex(d => d.start === c.start) === i).sort((a, b) => a.start - b.start);
  } catch (e) {}
  return chapters[id];
}
function chapterAt(t) {
  const list = chapters[videoId()] || [];
  let i = -1;
  for (let j = 0; j < list.length; j++) if (list[j].start <= t + 0.5) i = j;
  return { list, i };
}
async function jumpChapter(step) {
  const v = need(), list = await loadChapters(videoId());
  if (!list.length) throw new Error("this video has no chapters");
  const { i } = chapterAt(v.currentTime);
  // Back within the first 3 s of a chapter goes to the one before, like the player.
  const into = i >= 0 ? v.currentTime - list[i].start : 0;
  const to = step > 0 ? i + 1 : (into > 3 ? i : i - 1);
  const c = list[Math.max(0, Math.min(list.length - 1, to))];
  v.currentTime = c.start;
  return c.title;
}

// The transcript: the captions endpoint answers empty without the player's
// token, so read YouTube's own transcript panel (opened, read, closed again).
const transcripts = {};   // video id -> [[seconds, text]]
async function readTranscript() {
  const id = videoId();
  if (transcripts[id]) return transcripts[id];
  const segs = () => document.querySelectorAll("transcript-segment-view-model, ytd-transcript-segment-renderer");
  const panel = () => document.querySelector('ytd-engagement-panel-section-list-renderer[target-id*="transcript"]');
  const open = () => panel()?.getAttribute("visibility") === "ENGAGEMENT_PANEL_VISIBILITY_EXPANDED";
  const wasOpen = open();
  if (!wasOpen) {
    const b = document.querySelector("ytd-video-description-transcript-section-renderer button");
    if (!b) throw new Error("this video has no transcript");
    b.click();
  }
  // Segments of an earlier video can linger in the hidden panel: wait for it
  // to open, then for the list to stop changing.
  let last = -1;
  for (let n = 0; n < 60; n++) {
    await sleep(250);
    const c = open() ? segs().length : 0;
    if (c && c === last) break;
    last = c;
  }
  if (!segs().length) throw new Error("the transcript didn't load");
  const out = [...segs()].map(s => {
    const ts = s.querySelector(".ytwTranscriptSegmentViewModelTimestamp, .segment-timestamp")?.textContent.trim() || "0:00";
    const text = s.querySelector("span.ytAttributedStringHost, .segment-text")?.textContent.replace(/\s+/g, " ").trim() || "";
    return [ts.split(":").reduce((a, x) => a * 60 + Number(x), 0), text];
  });
  if (!wasOpen) panel()?.querySelector("#visibility-button button, button[aria-label='Close transcript']")?.click();
  return (transcripts[id] = out);
}

const RATES = [1, 1.25, 1.5, 1.75, 2];

vibeos.adapter({
  kind: "video",
  actions: {
    play() { const v = need(); v.paused ? v.play() : v.pause(); return v.paused ? "paused" : "playing"; },
    // {by: seconds} relative (default +10), or {to: seconds} absolute.
    seek({ by = 10, to } = {}) { const v = need(); v.currentTime = Math.max(0, to ?? v.currentTime + by); return Math.round(v.currentTime); },
    back() { const v = need(); v.currentTime = Math.max(0, v.currentTime - 10); return Math.round(v.currentTime); },
    chapterNext() { return jumpChapter(1); },
    chapterPrev() { return jumpChapter(-1); },
    // {rate} sets it; without, steps through 1, 1.25, 1.5, 1.75, 2.
    speed({ rate } = {}) {
      const v = need();
      v.playbackRate = rate ?? RATES[(RATES.indexOf(v.playbackRate) + 1) % RATES.length];
      return v.playbackRate;
    },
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
    // The whole transcript as "[m:ss] text" lines ({timestamps: false}: plain text).
    async transcript({ timestamps = true } = {}) {
      const t = await readTranscript();
      return timestamps ? t.map(([s, x]) => `[${clock(s)}] ${x}`).join("\n") : t.map(([, x]) => x).join(" ");
    },
  },
  record() {
    const v = video(), id = videoId();
    if (id) loadChapters(id);
    const { list, i } = chapterAt(v ? v.currentTime : 0);
    return {
      title: document.querySelector("h1.ytd-watch-metadata, #title h1")?.textContent.trim() || document.title,
      channel: document.querySelector("#owner #channel-name a, ytd-channel-name a")?.textContent.trim() || null,
      video: id,
      time: v ? Math.round(v.currentTime) : null,
      duration: v && isFinite(v.duration) ? Math.round(v.duration) : null,
      paused: v ? v.paused : null,
      rate: v ? v.playbackRate : null,
      chapter: i >= 0 ? list[i].title : null,
      chapters: list.map(c => `${clock(c.start)} ${c.title}`),
    };
  },
});
