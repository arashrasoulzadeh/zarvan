const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { chromium } = require('@playwright/test');
const root = path.resolve(__dirname, '..');

test('search retries failed and malformed responses and renders text safely', async () => {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage();
    let attempt = 0;
    await page.route('https://example.test/zarvan/**', async route => {
      if (route.request().url().endsWith('search-index.json')) {
        attempt++;
        if (attempt === 1) return route.fulfill({ status: 404 });
        if (attempt === 2) return route.fulfill({ body: 'invalid JSON' });
        if (attempt === 3) return route.abort('failed');
        return route.fulfill({ json: [
          { title: '<img src=x onerror=alert(1)>', section: 'A & B', text: 'safe', lang: 'en', url: 'safe/', desc: '<b>literal</b>' },
          { title: 'bad', section: 'bad', text: 'bad', lang: 'en', url: 'javascript:alert(1)' },
          { title: 'external', section: 'bad', text: 'bad', lang: 'en', url: 'https://other.test/' }
        ] });
      }
      return route.fulfill({ contentType: 'text/html', body: '<html lang="en" data-base="/zarvan/"><body><button id="zv-search-open">Search</button><div id="zv-search-modal"><input id="zv-search-input"><div id="zv-search-results"></div></div></body></html>' });
    });
    await page.goto('https://example.test/zarvan/');
    await page.addScriptTag({path: path.join(root, 'tool/site_assets/site.js')});
    for (let i=0; i<3; i++) {
      await page.click('#zv-search-open');
      await page.getByRole('status').filter({hasText:'Search could not load'}).waitFor();
      await page.keyboard.press('Escape');
    }
    await page.click('#zv-search-open');
    const results = page.locator('.zv-search-item');
    await results.first().waitFor();
    assert.equal(await results.count(), 1);
    assert.equal(await results.first().locator('strong').textContent(), '<img src=x onerror=alert(1)>');
    assert.equal(await results.first().locator('img').count(), 0);
    assert.equal(await results.first().getAttribute('href'), 'https://example.test/zarvan/safe/');
    await page.fill('#zv-search-input', 'nomatch');
    await page.getByRole('status').filter({hasText:'No matching pages'}).waitFor();
  } finally { await browser.close(); }
});

test('embedded docs handle repeated navigation and missing optional nodes', async () => {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage();
    const errors = [];
    page.on('pageerror', e => errors.push(String(e)));
    await page.route('https://example.test/**', route => route.fulfill({contentType:'text/html',body:'<body></body>'}));
    await page.goto('https://example.test/');
    await page.evaluate(() => {
      const callbacks = [];
      window.document$ = {subscribe: fn => callbacks.push(fn)};
      window.navigate = () => callbacks.forEach(fn => fn());
      const add = window.addEventListener.bind(window);
      const remove = window.removeEventListener.bind(window);
      const listeners = new Set();
      window.messageCount = () => listeners.size;
      window.addEventListener = (name, fn, ...args) => {if(name==='message')listeners.add(fn);add(name,fn,...args);};
      window.removeEventListener = (name, fn, ...args) => {if(name==='message')listeners.delete(fn);remove(name,fn,...args);};
    });
    const dir=path.join(root,'packages/zarvan_studio/assets/studio_docs/docs/javascripts');
    await page.addScriptTag({path:path.join(dir,'rtl.js')});
    await page.addScriptTag({path:path.join(dir,'showcase.js')});
    for (let i=0;i<4;i++) {
      await page.evaluate(() => {
        history.pushState({}, '', '/fa/demo/');
        document.body.innerHTML='<div class="zv-live-demo"><iframe src="about:blank"></iframe><button data-demo="one">One</button></div>';
        navigate();navigate();
      });
      assert.equal(await page.evaluate(()=>messageCount()),1);
      assert.equal(await page.locator('body').evaluate(el=>el.classList.contains('zv-rtl')),true);
      await page.click('button');
      await page.evaluate(()=>{history.pushState({}, '', '/en/');document.body.innerHTML='<div class="zv-live-demo"></div>';navigate();});
      assert.equal(await page.evaluate(()=>messageCount()),0);
      assert.equal(await page.locator('body').evaluate(el=>el.classList.contains('zv-rtl')),false);
    }
    // A delayed ready message must only hide the current iframe's spinner.
    await page.evaluate(() => {
      document.body.innerHTML='<div class="zv-live-demo"><iframe src="about:blank"></iframe><span class="zv-spin"></span></div>';
      navigate();
      window.dispatchEvent(new MessageEvent('message', {data:'zarvan-ready', source:window}));
    });
    assert.equal(await page.locator('.zv-spin').evaluate(el=>el.classList.contains('off')),false);
    await page.evaluate(() => {
      const frame = document.querySelector('iframe');
      setTimeout(() => window.dispatchEvent(new MessageEvent('message', {data:'zarvan-ready', source:frame.contentWindow})),50);
    });
    await page.locator('.zv-spin.off').waitFor({state:'attached'});
    assert.equal(await page.evaluate(()=>messageCount()),1);
    assert.deepEqual(errors,[]);
  } finally { await browser.close(); }
});

test('generated EN and FA pages exercise navigation, theme, clipboard, search and demo routing', async () => {
  const fs = require('node:fs');
  const os = require('node:os');
  const {execFileSync} = require('node:child_process');
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'zarvan-site-'));
  const site = path.join(temp,'site');
  const browser = await chromium.launch();
  try {
    execFileSync('python3',[path.join(root,'tool/build_site.py'),'--strict','--out',site],{cwd:root,stdio:'pipe'});
    const context = await browser.newContext();
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', e => errors.push(String(e)));
    await page.addInitScript(() => {
      window.copied = [];
      window.rejectCopy = false;
      Object.defineProperty(navigator,'clipboard',{value:{writeText: async value => {
        if (window.rejectCopy) throw new Error('denied');
        window.copied.push(value);
      }}});
      document.execCommand = () => false;
    });
    const types = {'.html':'text/html','.js':'application/javascript','.css':'text/css','.json':'application/json','.md':'text/plain','.png':'image/png','.jpg':'image/jpeg','.svg':'image/svg+xml'};
    await page.route('**/*', route => {
      const url = new URL(route.request().url());
      if (url.origin !== 'https://example.test') return route.abort();
      let name = decodeURIComponent(url.pathname).replace(/^\/zarvan\//,'');
      if (name.startsWith('showcase/app/')) return route.fulfill({
        contentType:'text/html',body:'<script>parent.postMessage("zarvan-ready","*")</script>'
      });
      if (!name || name.endsWith('/')) name += 'index.html';
      const file = path.resolve(site,name);
      if (!file.startsWith(site+path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) return route.fulfill({status:404});
      return route.fulfill({contentType:types[path.extname(file)] || 'application/octet-stream',body:fs.readFileSync(file)});
    });
    await page.goto('https://example.test/zarvan/showcase/');
    assert.equal(await page.locator('html').getAttribute('dir'),'ltr');
    const before = await page.locator('html').getAttribute('data-theme');
    await page.click('#zv-theme');
    const theme = await page.locator('html').getAttribute('data-theme');
    assert.notEqual(before,theme);
    const copy = page.locator('.zv-code-copy').first();
    await copy.click();
    await copy.locator('xpath=..').locator('.is-done').waitFor({state:'attached'});
    assert.equal(await page.evaluate(()=>copied[0]),await copy.locator('xpath=..').locator('pre').innerText());
    await page.click('#zv-copy-md');
    await page.locator('#zv-copy-md.is-done').waitFor({state:'attached'});
    assert.match(await page.evaluate(()=>copied[1]),/^Source: showcase\.md/);
    await page.evaluate(()=>{window.rejectCopy=true;});
    await copy.click();
    await page.waitForFunction(()=>document.querySelector('.zv-code-copy').textContent==='Copy failed');
    assert.equal(await copy.evaluate(el=>el.classList.contains('is-done')),false);
    await page.click('#zv-search-open');
    await page.fill('#zv-search-input','Showcase');
    await page.locator('.zv-search-item').first().waitFor();
    assert.ok(await page.locator('.zv-search-item').count());
    await page.keyboard.press('Escape');
    await page.locator('.zv-live-demo button[data-demo="snake"]').click();
    assert.equal(new URL(await page.locator('.zv-live-demo iframe').getAttribute('src'),page.url()).pathname,'/zarvan/showcase/app/');
    await page.locator('.zv-lang-toggle a').filter({hasText:'فارسی'}).click();
    await page.waitForURL('**/fa/showcase/');
    assert.equal(await page.locator('html').getAttribute('dir'),'rtl');
    assert.equal(await page.locator('html').getAttribute('data-theme'),theme);
    await page.locator('.zv-live-demo button[data-demo="snake"]').click();
    assert.equal(new URL(await page.locator('.zv-live-demo iframe').getAttribute('src'),page.url()).pathname,'/zarvan/showcase/app/');
    assert.deepEqual(errors,[]);
  } finally {
    await browser.close();
    fs.rmSync(temp,{recursive:true,force:true});
  }
});
