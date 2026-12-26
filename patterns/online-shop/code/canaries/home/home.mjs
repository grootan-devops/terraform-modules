// Opens the home page like a customer, every five minutes.
import { synthetics } from '@amzn/synthetics-playwright';

export const handler = async () => {
  try {
    const browser = await synthetics.launch();
    const page = await synthetics.newPage(browser);
    const answer = await page.goto(process.env.SHOP_URL, { timeout: 20000 });
    if (!answer || answer.status() !== 200) {
      throw new Error(`the home page answered ${answer ? answer.status() : 'nothing'}`);
    }
    await page.screenshot({ path: '/tmp/home.png' });
  } finally {
    await synthetics.close();
  }
};
