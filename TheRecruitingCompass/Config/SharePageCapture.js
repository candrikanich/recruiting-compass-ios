// Runs inside the Safari page being shared. Its return value is handed to ShareViewController.
var SharePageCapture = function () {};

SharePageCapture.prototype = {
  run: function (args) {
    var texts = function (selector, limit) {
      return Array.prototype.slice.call(document.querySelectorAll(selector), 0, limit)
        .map(function (node) { return (node.innerText || node.textContent || "").trim().slice(0, 2000); })
        .filter(function (text) { return text.length > 0; });
    };
    var structured = Array.prototype.slice
      .call(document.querySelectorAll('script[type="application/ld+json"]'), 0, 10)
      .map(function (node) { return (node.textContent || "").slice(0, 5000); });
    var body = document.body ? document.body.innerText || "" : "";
    args.completionFunction({
      url: document.location.href,
      title: document.title || "",
      headings: texts("h1, h2, h3", 20),
      structuredData: structured,
      text: body.slice(0, 60000),
      frameCount: document.querySelectorAll("iframe").length
    });
  },
  finalize: function () {}
};

var ExtensionPreprocessingJS = new SharePageCapture();
