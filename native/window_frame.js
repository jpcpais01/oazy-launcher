// The WebView paints right up to the edge. Keep the resize target transparent
// and outside the app-region used by Chromium for native caption dragging.
(() => {
	const wv = window.chrome && window.chrome.webview;
	if (!wv) return;
	const style = document.createElement('style');
	style.textContent = `
		#oazy-resize-top {
			position: fixed; top: 0; left: 0; right: 0; height: 4px; z-index: 2147483647;
			app-region: no-drag; -webkit-app-region: no-drag; cursor: ns-resize;
		}
		#oazy-resize-top::before, #oazy-resize-top::after {
			content: ""; position: absolute; top: 0; bottom: 0; width: 12px;
		}
		#oazy-resize-top::before { left: 0; cursor: nwse-resize; }
		#oazy-resize-top::after { right: 0; cursor: nesw-resize; }
		body.maximized #oazy-resize-top, body.fullscreen #oazy-resize-top { display: none; }
	`;
	document.head.appendChild(style);
	const edge = document.createElement('div');
	edge.id = 'oazy-resize-top';
	edge.addEventListener('mousedown', event => {
		if (event.button !== 0) return;
		event.preventDefault();
		event.stopPropagation();
		wv.postMessage({ t: 'frameResize' });
	});
	document.body.appendChild(edge);
})();
