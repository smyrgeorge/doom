// A Markdown file's page printed to a PDF (config/markdown/pdf.el), by the
// headless Chrome of mermaid-cli's puppeteer (mmdc's: no other to install).
//
//   node pdf.mjs JOB.json
//
// JOB: {html, pdf, from, paper, margin, footer, launch, timeout, wait}: the
// page's file, the PDF to write, mermaid-cli's package.json (its puppeteer
// found from it), the paper ("A4", "Letter"), the margins, the footer's
// template (page numbers), puppeteer's launch options (another Chrome, no
// sandbox as root), the page's load timeout and how long its diagrams are
// waited for (ms). The page loaded (its stylesheets and scripts from a CDN),
// its diagrams drawn, code highlighted, fonts and images loaded
// (window.mdPdfReady), it's printed: its backgrounds, an outline from its
// headings, tagged, links kept. An error: its message on stderr, exit 1.

import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
import fs from "node:fs";

async function main() {
  const job = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
  const require = createRequire(job.from);
  const puppeteer = (await import(pathToFileURL(require.resolve("puppeteer")).href)).default;
  const browser = await puppeteer.launch({ headless: "shell", ...(job.launch || {}) });
  try {
    const page = await browser.newPage();
    await page.emulateMediaType("print");
    await page.goto(pathToFileURL(job.html).href, { waitUntil: "networkidle0", timeout: job.timeout });
    // Not ready in time (mermaid.js not reached: offline): printed as it is.
    await page
      .waitForFunction(() => !window.mdPdfReady || window.mdPdfReady(), { timeout: job.wait, polling: 100 })
      .catch(() => {});
    await page.pdf({
      path: job.pdf,
      format: job.paper,
      printBackground: true,
      outline: true,
      tagged: true,
      displayHeaderFooter: true,
      headerTemplate: "<span></span>",
      footerTemplate: job.footer,
      margin: job.margin,
    });
  } finally {
    await browser.close();
  }
}

main().catch((error) => {
  process.stderr.write(`${error && error.message ? error.message : error}\n`);
  process.exit(1);
});
