// Compiles the game's WebGL programs while the engine downloads.
//
// WebGL compiles a program when it is first used, on the spot: on a first
// visit that is seconds of frozen menu and loading screen. This script (in
// the page's head, before the engine) compiles the same programs, listed in
// shader_prewarm.json, on a throwaway context in the background; the
// engine's own compiles then come out of the browser's program cache, which
// goes by the source text. Nothing depends on it: a program missing from
// the list, or one that changed since, compiles when it is needed, as ever.
//
// The list is recorded by tools/web_shader_prewarm.py. `?prewarm=<n>` in the
// page's address sets how many compile at once (0 turns this off).
// Progress: window.shaderPrewarm.
(() => {
	'use strict';
	// Programs compiling at once. The engine's first call waits for these, so
	// it bounds the start's delay when the download ends first.
	const IN_FLIGHT = 3;
	const POLL_MS = 10;
	const LIST = 'shader_prewarm.json';
	const MULTIVIEW = /#if defined\(GL_OVR_multiview2\)\n[^]*?#endif\n(layout\(num_views=2\) in;\n)?#define ViewIndex gl_ViewID_OVR\n/;

	const state = { status: 'off', total: 0, done: 0, failed: 0, startMs: 0, endMs: 0, engineStartMs: 0, doneAtEngineStart: 0 };
	window.shaderPrewarm = state;
	const asked = new URLSearchParams(location.search).get('prewarm');
	const inFlight = asked === null ? IN_FLIGHT : Number(asked);
	if (!(inFlight > 0) || !window.WebGL2RenderingContext) {
		return;
	}

	let engineRunning = false;
	const canvasProto = HTMLCanvasElement.prototype;
	const getContext = canvasProto.getContext;
	const ownCanvas = document.createElement('canvas');
	// The engine asking for the page's canvas is its first use of the GPU
	// (its page also tests for WebGL at load, on a canvas out of the page).
	// From then on nothing new is started: compiles share the GPU's queue
	// with the game, which would hitch in menus and matches.
	canvasProto.getContext = function (type, ...rest) {
		if (this.isConnected && String(type).startsWith('webgl')) {
			canvasProto.getContext = getContext;
			engineRunning = true;
			state.doneAtEngineStart = state.done;
			state.engineStartMs = performance.now();
		}
		return getContext.call(this, type, ...rest);
	};

	const sleep = (ms) => new Promise((resolve) => { setTimeout(resolve, ms); });

	async function run() {
		const response = await fetch(LIST);
		if (!response.ok) {
			state.status = 'no list';
			return;
		}
		const list = await response.json();
		if (engineRunning) {
			state.status = 'stopped';
			return;
		}
		ownCanvas.width = 1;
		ownCanvas.height = 1;
		const gl = getContext.call(ownCanvas, 'webgl2', list.context);
		// Without the extension, asking for a result blocks the page.
		const parallel = gl && gl.getExtension('KHR_parallel_shader_compile');
		if (!parallel) {
			state.status = gl ? 'no parallel compile' : 'no webgl2';
			return;
		}
		// The engine turns on every extension; some sources need one.
		for (const name of gl.getSupportedExtensions()) {
			gl.getExtension(name);
		}

		// The one part of the text that goes by the machine: the list is
		// recorded with multiview (Chrome); without it (Safari, Firefox) the
		// engine writes this instead.
		const multiview = gl.getExtension('OVR_multiview2') || gl.getExtension('OCULUS_multiview');
		const source = (blocks) => {
			const text = blocks.map((b) => list.blocks[b]).join('\n\n');
			return multiview ? text : text.replace(MULTIVIEW, '#define EMULATE_MULTIVIEW\n');
		};
		const start = (entry) => {
			const program = gl.createProgram();
			for (const [type, blocks] of [[gl.VERTEX_SHADER, entry.v], [gl.FRAGMENT_SHADER, entry.f]]) {
				const shader = gl.createShader(type);
				gl.shaderSource(shader, source(blocks));
				gl.compileShader(shader);
				gl.attachShader(program, shader);
				gl.deleteShader(shader);
			}
			if (entry.t) {
				gl.transformFeedbackVaryings(program, entry.t[0], entry.t[1]);
			}
			gl.linkProgram(program);
			return program;
		};

		state.status = 'compiling';
		state.total = list.programs.length;
		state.startMs = performance.now();
		let next = 0;
		let compiling = [];
		while (((next < state.total && !engineRunning) || compiling.length > 0) && !gl.isContextLost()) {
			compiling = compiling.filter((program) => {
				if (!gl.getProgramParameter(program, parallel.COMPLETION_STATUS_KHR)) {
					return true;
				}
				state.done += 1;
				state.failed += gl.getProgramParameter(program, gl.LINK_STATUS) ? 0 : 1;
				gl.deleteProgram(program);
				return false;
			});
			while (next < state.total && !engineRunning && compiling.length < inFlight) {
				compiling.push(start(list.programs[next]));
				next += 1;
			}
			await sleep(POLL_MS);
		}
		state.endMs = performance.now();
		state.status = gl.isContextLost() ? 'context lost' : (next < state.total ? 'stopped' : 'done');
		const lose = gl.getExtension('WEBGL_lose_context');
		if (lose) {
			lose.loseContext();
		}
	}

	run().catch((error) => {
		state.status = `failed: ${error}`;
	});
})();
