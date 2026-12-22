import Foundation

/// JavaScript CommonJS bootstrap injected into each isolated `JSContext` for LNReader v3 plugins.
public enum NovelJSBootstrap {
    public static let source = """
    var globalThis = this;
    var module = { exports: {} };
    var exports = module.exports;

    var __bokrdBuiltins = {
      "@libs/novelStatus": {
        NovelStatus: {
          Unknown: "Unknown",
          Ongoing: "Ongoing",
          Completed: "Completed",
          Licensed: "Licensed",
          PublishingFinished: "Publishing Finished",
          Cancelled: "Cancelled",
          OnHiatus: "On Hiatus"
        }
      },
      "@libs/defaultCover": {
        defaultCover: ""
      },
      "@libs/filterInputs": {
        FilterTypes: {
          TextInput: "Text",
          Picker: "Picker",
          CheckboxGroup: "Checkbox",
          Switch: "Switch",
          ExcludableCheckboxGroup: "XCheckbox"
        }
      },
      "@libs/fetch": {
        fetchApi: function(url, init) {
          var body = __bokrdFetch(url, (init && init.method) || "GET", (init && init.headers) || {});
          return Promise.resolve({
            ok: true,
            status: 200,
            text: function() { return Promise.resolve(body); },
            json: function() { return Promise.resolve(JSON.parse(body)); }
          });
        },
        fetchText: function(url, init) {
          return Promise.resolve(__bokrdFetch(url, (init && init.method) || "GET", (init && init.headers) || {}));
        },
        fetchProto: function() {
          throw new Error("MISSING_MODULE:@libs/fetch.fetchProto");
        }
      },
      "cheerio": {
        load: function(html) {
          return function(selector) {
            var raw = __bokrdCheerioSelect(String(html || ""), String(selector || ""));
            var nodes = JSON.parse(raw || "[]");
            return {
              length: nodes.length,
              text: function() { return nodes.map(function(n) { return n.text; }).join(""); },
              html: function() { return nodes.length ? nodes[0].html : ""; },
              attr: function(name) { return nodes.length ? (nodes[0].attrs[name] || undefined) : undefined; },
              first: function() {
                var n = nodes[0];
                return {
                  text: function() { return n ? n.text : ""; },
                  html: function() { return n ? n.html : ""; },
                  attr: function(name) { return n ? (n.attrs[name] || undefined) : undefined; }
                };
              },
              each: function(cb) {
                nodes.forEach(function(n, idx) {
                  cb(idx, {
                    text: function() { return n.text; },
                    html: function() { return n.html; },
                    attr: function(name) { return n.attrs[name] || undefined; }
                  });
                });
              }
            };
          };
        }
      }
    };

    function require(name) {
      if (Object.prototype.hasOwnProperty.call(__bokrdBuiltins, name)) {
        return __bokrdBuiltins[name];
      }
      throw new Error("MISSING_MODULE:" + name);
    }

    function setTimeout(fn) {
      if (typeof fn === "function") { fn(); }
      return 0;
    }
    function clearTimeout() {}
    """
}
