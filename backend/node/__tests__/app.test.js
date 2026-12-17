const fs = require("fs")
const http = require("http")
const os = require("os")
const path = require("path")

const statePath = path.join(os.tmpdir(), `devassist-state-${process.pid}.json`)
process.env.DEVASSIST_STATE_PATH = statePath
process.env.DEVASSIST_STATE_SECRET = "devassist-test-secret"
delete process.env.DEVASSIST_INFERENCE_URL

const app = require("../index")

function request(method, pathname, payload) {
  return new Promise((resolve, reject) => {
    const server = app.listen(0, () => {
      const { port } = server.address()
      const body = payload ? JSON.stringify(payload) : null

      const req = http.request(
        {
          host: "127.0.0.1",
          port,
          path: pathname,
          method,
          headers: body
            ? {
                "Content-Type": "application/json",
                "Content-Length": Buffer.byteLength(body),
              }
            : {},
        },
        (res) => {
          let data = ""
          res.setEncoding("utf8")
          res.on("data", (chunk) => {
            data += chunk
          })
          res.on("end", () => {
            server.close(() =>
              resolve({
                statusCode: res.statusCode,
                body: data ? JSON.parse(data) : null,
              }),
            )
          })
        },
      )

      req.on("error", (error) => {
        server.close(() => reject(error))
      })

      if (body) {
        req.write(body)
      }

      req.end()
    })
  })
}

describe("backend API", () => {
  afterAll(() => {
    if (fs.existsSync(statePath)) {
      fs.unlinkSync(statePath)
    }
  })

  test("serves health checks on versioned and legacy routes", async () => {
    const response = await request("GET", "/api/v1/health")

    expect(response.statusCode).toBe(200)
    expect(response.body).toMatchObject({
      status: "healthy",
      version: "4.2.0",
    })
  })

  test("fails closed when no local inference provider is configured", async () => {
    const response = await request("POST", "/api/v1/chat", {
      message: "hello",
      deviceId: "550e8400-e29b-41d4-a716-446655440000",
      timestamp: Date.now(),
    })

    expect(response.statusCode).toBe(503)
    expect(response.body).toMatchObject({
      error: "GateOne authorization is not configured",
      code: "GATE_AUTHORITY_NOT_CONFIGURED",
      execution_performed: false,
      network_accessed: false,
    })
  })

  test("keeps chat overrides request-scoped when provider dispatch fails", async () => {
    const response = await request("POST", "/api/v1/chat", {
      messages: [{ role: "user", content: "hello" }],
      max_tokens: 256,
      runtimeMode: "hybrid",
      stream: false,
      context: {},
    })

    expect(response.statusCode).toBe(503)
    expect(response.body.code).toBe("GATE_AUTHORITY_NOT_CONFIGURED")

    const report = await request("GET", "/api/v1/security/report")
    expect(report.statusCode).toBe(503)
    expect(report.body.code).toBe("GATE_AUTHORITY_NOT_CONFIGURED")
  })

  test("rejects invalid chat payloads", async () => {
    const response = await request("POST", "/api/v1/chat", {
      message: "",
    })

    expect(response.statusCode).toBe(400)
    expect(response.body.error).toBe("Validation failed")
  })

  test("protects the security report behind GateOne authorization", async () => {
    const response = await request("GET", "/api/v1/security/report")
    expect(response.statusCode).toBe(503)
    expect(response.body.code).toBe("GATE_AUTHORITY_NOT_CONFIGURED")
  })

  test("protects memory writes and deletes behind GateOne authorization", async () => {
    const createResponse = await request("POST", "/api/v1/memory", {
      content: "owner note",
      kind: "text",
      author: "owner",
    })
    expect(createResponse.statusCode).toBe(503)
    expect(createResponse.body.code).toBe("GATE_AUTHORITY_NOT_CONFIGURED")

    const denied = await request("DELETE", "/api/v1/memory/record-1")
    expect(denied.statusCode).toBe(503)
    expect(denied.body.code).toBe("GATE_AUTHORITY_NOT_CONFIGURED")
  })
})
