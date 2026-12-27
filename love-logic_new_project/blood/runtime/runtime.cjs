// The modules are pure. A second invocation is safe if the output buffer was too small.
module.exports = function createCall(bytes) {
  const module = new WebAssembly.Module(bytes);
  let instance;
  const encoder = new TextEncoder();
  const decoder = new TextDecoder('utf-8', { fatal: true });

  function invoke(input) {
    if (!instance) {
      instance = new WebAssembly.Instance(module).exports;
      instance.__wasm_call_ctors?.();
    }
    const { memory, blood_alloc, blood_free } = instance;
    let capacity = Math.max(1024, input.length);
    for (;;) {
      const size = input.length + capacity;
      const ptr = blood_alloc(size, 16) >>> 0;
      if (!ptr) throw new RangeError('Blood allocation failed');
      try {
        new Uint8Array(memory.buffer, ptr, input.length).set(input);
        const out = ptr + input.length;
        const used = instance.invoke(ptr, input.length, out, capacity) >>> 0;
        if (used <= capacity) {
          return decoder.decode(new Uint8Array(memory.buffer, out, used));
        }
        capacity = used;
      } finally {
        blood_free(ptr, size);
      }
    }
  }

  return request => {
    let json;
    try {
      json = invoke(encoder.encode(JSON.stringify(request)));
    } catch (error) {
      // A trapped module can have a dirty stack and live allocations.
      instance = undefined;
      throw error;
    }
    const result = JSON.parse(json);
    if (result?.error && typeof result.error === 'string') throw new Error(result.error);
    return result;
  };
};
