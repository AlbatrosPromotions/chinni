// Runs the bot on this Mac with a pretend Telegram, to try the app without sending anything to anybody:
//   node bot/pretend.mjs 8788
//   CHINNI_FEEDBACK_URL=http://127.0.0.1:8788 .build/debug/Chinni
// Prints what the author would get. FAIL=1 turns everything away.
import { createServer } from "node:http";
import worker from "./worker.js";

const port = Number(process.argv[2] ?? 8788);
const env = { BOT_TOKEN: "0:sinov", BOT_NAME: "sinov_bot", OWNER: "1", HOOK_SECRET: "sinov", TELEGRAM: `http://127.0.0.1:${port}` };
let count = 0;

createServer(async (req, res) => {
  const parts = [];
  for await (const p of req) parts.push(p);
  const body = Buffer.concat(parts);
  if (req.url.startsWith("/bot0:sinov/")) {
    console.log(`${req.url.split("/").pop()}\n${JSON.parse(body).text}\n`);
    res.setHeader("content-type", "application/json");
    return res.end(JSON.stringify({ ok: !process.env.FAIL, result: { message_id: ++count } }));
  }
  console.log(req.method, req.url, JSON.stringify(req.headers));
  const answer = await worker.fetch(new Request(`http://127.0.0.1:${port}${req.url}`, { method: req.method, headers: req.headers, ...(body.length && { body }) }), env);
  res.writeHead(answer.status, Object.fromEntries(answer.headers));
  res.end(Buffer.from(await answer.arrayBuffer()));
}).listen(port, "127.0.0.1", () => console.log(`http://127.0.0.1:${port}`));
