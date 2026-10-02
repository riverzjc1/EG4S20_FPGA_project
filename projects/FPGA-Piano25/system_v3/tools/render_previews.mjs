import {createRequire} from 'node:module';
import path from 'node:path';
const require=createRequire('C:/Users/sanduo/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/package.json');
const sharp=require('sharp');
const dir=process.argv[2];
for(const name of ['assembly_iso','assembly_top','module_exploded']) {
 await sharp(path.join(dir,name+'.svg')).png().toFile(path.join(dir,name+'.png'));
 console.log('RENDERED',name);
}
