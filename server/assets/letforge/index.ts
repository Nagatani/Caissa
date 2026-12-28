// 導入済みの部品の入口。`letforge add` のたびに作り直されるので、直接編集しない。
import { startLetforge } from './kit/elements/index';
import './web-components/tl-segmented-control';
import './web-components/tl-select';
import './web-components/tl-switch';

export * from './kit/elements/index';

/** 読み込むと、ページ全体の tl-* 要素にテーマ・音・アイコンの連動が付く。 */
export const letforge = startLetforge({ initial: { preset: 'minimal' } });
