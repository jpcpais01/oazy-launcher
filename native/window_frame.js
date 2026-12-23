// The WebView paints right up to the edge. Keep the resize target transparent
// and outside the app-region used by Chromium for native caption dragging.
(() => {
	const wv = window.chrome && window.chrome.webview;
	if (!wv) return;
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
