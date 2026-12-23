// Runs inside the Safari page being shared. What it returns goes to ShareViewController and stays on the phone.
var SharePageCapture = function () {};

SharePageCapture.prototype = {
  run: function (args) {
    var headings = Array.prototype.slice.call(document.querySelectorAll("h1, h2, h3"), 0, 20)
      .map(function (node) { return (node.innerText || node.textContent || "").trim().slice(0, 500); })
      .filter(function (text) { return text.length > 0; });
    args.completionFunction({
      url: document.location.href,
      isPDF: document.contentType === "application/pdf",
      title: (document.title || "").slice(0, 300),
      headings: headings,
      text: (document.body ? document.body.innerText || "" : "").slice(0, 60000)
    });
  },
  finalize: function () {}
};

var ExtensionPreprocessingJS = new SharePageCapture();
