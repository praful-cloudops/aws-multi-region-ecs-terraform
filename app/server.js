const http = require("http");

const port = process.env.PORT || 8080;
const region = process.env.AWS_REGION || "local";

const server = http.createServer((req, res) => {
  if (req.url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json" });
    return res.end(JSON.stringify({ status: "ok", region }));
  }

  if (req.url === "/orders" && req.method === "GET") {
    res.writeHead(200, { "Content-Type": "application/json" });
    return res.end(JSON.stringify({ orders: [], servedFrom: region }));
  }

  res.writeHead(404, { "Content-Type": "application/json" });
  res.end(JSON.stringify({ error: "not found" }));
});

server.listen(port, () => console.log(`listening on ${port} (${region})`));

process.on("SIGTERM", () => server.close(() => process.exit(0)));
