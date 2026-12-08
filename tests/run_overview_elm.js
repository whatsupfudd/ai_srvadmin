// Run the actual compiled Elm decoder, not a JavaScript replica.
const path = require('path');
const fs = require('fs');
const compiled = process.argv[2];
if (!compiled) throw Error('Pass the compiled Tests.Overview JS path');
const fixture = JSON.parse(fs.readFileSync(path.join(__dirname,'fixtures','overview.json'),'utf8'));
const { Elm } = require(path.resolve(compiled));
const app = Elm.Tests.Overview.init({ flags: fixture });
const timer = setTimeout(() => { console.error('No Elm test report'); process.exit(1); }, 5000);
app.ports.report.subscribe(rows => {
    clearTimeout(timer);
    rows.forEach(row => console.log(`${row.ok ? 'PASS' : 'FAIL'}: ${row.label}`));
    if (rows.some(row => !row.ok)) process.exitCode = 1;
});
