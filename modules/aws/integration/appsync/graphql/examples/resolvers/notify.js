export function request(ctx) {
  return { payload: { id: ctx.args.id, customer: ctx.args.customer, status: ctx.args.status } };
}

export function response(ctx) {
  return ctx.result;
}
