// Development only: send Ruby to an already enabled local SketchUp MCP bridge.
// Usage: node scripts/sketchup_rpc.cjs path/to/probe.rb
// Without a file, read Ruby from stdin. Never shipped in the extension.
const fs = require('fs');
const net = require('net');
const code = fs.readFileSync(process.argv[2] || 0, 'utf8').replace(/^\uFEFF/, '');
const socket = net.createConnection({ host: '127.0.0.1', port: 9876 }, () => {
  send(1, 'hello', { client_version: '0.3.0' });
});
let buffered = Buffer.alloc(0);
function send(id, method, params) {
  const body = Buffer.from(JSON.stringify({ jsonrpc: '2.0', id, method, params }));
  const header = Buffer.alloc(4);
  header.writeUInt32BE(body.length);
  socket.write(Buffer.concat([header, body]));
}
socket.setTimeout(60000);
socket.on('data', chunk => {
  buffered = Buffer.concat([buffered, chunk]);
  while (buffered.length >= 4 && buffered.length >= 4 + buffered.readUInt32BE(0)) {
    const size = buffered.readUInt32BE(0);
    const reply = JSON.parse(buffered.subarray(4, 4 + size).toString('utf8'));
    buffered = buffered.subarray(4 + size);
    if (reply.error) {
      console.error(JSON.stringify(reply.error));
      process.exitCode = 1;
      socket.end();
    } else if (reply.id === 1) {
      send(2, 'tools/call', { name: 'eval_ruby', arguments: { code } });
    } else if (reply.id === 2) {
      for (const item of reply.result.content || []) {
        if (item.type === 'text') console.log(item.text);
      }
      socket.end();
    }
  }
});
socket.on('timeout', () => {
  console.error('SketchUp did not answer within 60 seconds.');
  process.exitCode = 1;
  socket.destroy();
});
socket.on('error', error => {
  console.error(error.message);
  process.exitCode = 1;
});
