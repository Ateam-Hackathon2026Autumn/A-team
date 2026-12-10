import { contentJson } from './publicContentApi';
import { apiFetch } from './client';
import { toApiError } from './apiError';
import type {
  OrderSummary,
  OrderDetail,
  OrderCreateBody,
  OrderInput,
  OrderReceipt,
  OrderQuery,
} from '../types/consumerOrder';
import type { PageResult } from '../types/experience';

export function getConsumerOrders(
  query: OrderQuery = {},
  signal?: AbortSignal,
) {
  const params = new URLSearchParams({
    page: String(query.page ?? 1),
    pageSize: '20',
  });
  if (query.paymentStatus) params.set('paymentStatus', query.paymentStatus);
  return contentJson<PageResult<OrderSummary>>(
    `/api/v1/users/me/orders?${params}`,
    signal,
  );
}
export const getConsumerOrder = (id: number, signal?: AbortSignal) =>
  contentJson<OrderDetail>(`/api/v1/users/me/orders/${id}`, signal);

export async function createConsumerOrder(
  input: OrderInput,
  key: string,
): Promise<OrderReceipt> {
  // StrictSerializerが受け付ける項目のみ送る。
  // 型を OrderCreateBody にしているので、定義書にない項目を足したり、項目名を間違えたりすると型エラーになる。
  const body: OrderCreateBody = {
    ...(input.shippingAddress
      ? { shippingAddress: input.shippingAddress }
      : { addressId: input.addressId }),
    paymentMethod: input.paymentMethod,
    expectedGrandTotal: input.expectedGrandTotal,
  };
  const response = await apiFetch('/api/v1/orders', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
    body: JSON.stringify(body),
  });
  if (!response.ok)
    throw await toApiError(
      response,
      '注文を受け付けられませんでした。カートをご確認ください。',
    );
  return response.json() as Promise<OrderReceipt>;
}
