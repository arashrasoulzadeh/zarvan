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
