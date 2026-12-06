// O número do slide vai no endereço (#3) para recarregar no mesmo ponto; o
// clique no terço esquerdo volta, porque avançar é o gesto mais comum.
(function () {
  var deck = document.querySelector(".deck");
  var slides = Array.prototype.slice.call(document.querySelectorAll(".slide"));
  var progress = document.querySelector(".progress");
  var title = document.title.split(" — ")[0];
  var current = 0;

  slides.forEach(function (slide, i) {
    var footer = document.createElement("div");
    footer.className = "footer";
    footer.innerHTML = "<span>" + title + "</span><span>" + (i + 1) + " / " + slides.length + "</span>";
    if (i > 0) slide.appendChild(footer);
  });

  function fit() {
    var scale = Math.min(window.innerWidth / 1280, window.innerHeight / 720);
    deck.style.setProperty("--s", scale);
  }

  function show(n) {
    current = Math.max(0, Math.min(slides.length - 1, n));
    slides.forEach(function (slide, i) {
      var on = i === current;
      slide.classList.toggle("on", on);
      // Só o vídeo do slide à vista roda: vários tocando juntos pesam e
      // começam no meio quando o slide aparece.
      slide.querySelectorAll("video").forEach(function (video) {
        if (on) { video.currentTime = 0; video.play().catch(function () {}); } else { video.pause(); }
      });
    });
    progress.style.width = ((current + 1) / slides.length) * 100 + "%";
    history.replaceState(null, "", "#" + (current + 1));
  }

  document.addEventListener("keydown", function (event) {
    if (["ArrowRight", "PageDown", " ", "Enter"].indexOf(event.key) >= 0) { show(current + 1); event.preventDefault(); }
    if (["ArrowLeft", "PageUp", "Backspace"].indexOf(event.key) >= 0) { show(current - 1); event.preventDefault(); }
    if (event.key === "Home") show(0);
    if (event.key === "End") show(slides.length - 1);
    if (event.key === "f") document.documentElement.requestFullscreen && document.documentElement.requestFullscreen();
  });
  document.addEventListener("click", function (event) {
    if (event.target.closest("a")) return;
    show(current + (event.clientX > window.innerWidth / 3 ? 1 : -1));
  });

  window.addEventListener("resize", fit);
  fit();
  show((parseInt(location.hash.slice(1), 10) || 1) - 1);
})();
