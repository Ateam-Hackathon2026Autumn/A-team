// 注文を作る API（POST /api/v1/orders）の型は手で書かず、API の定義書から作った型を使う。
// 定義書: backend/openapi.yaml → 型: src/api/schema.d.ts（npm run gen:api で作り直す）
// バックエンドが項目名や型を変えると schema.d.ts が変わり、合わなくなった箇所が型エラーになる。
import type { components } from '../api/schema';

type Schemas = components['schemas'];

/** 注文を作るときに送る本文（定義書のまま） */
export type OrderCreateBody = Schemas['OrderCreate'];

/** お届け先の入力フォーム。項目は定義書と同じで、フォームでは空欄も '' として全項目を持つ */
export type ShippingAddress = {
  [K in keyof Schemas['ShippingAddress']]-?: NonNullable<
    Schemas['ShippingAddress'][K]
  >;
};
export type OrderSummary = {
  id: number;
  orderNo: string;
  paymentStatus: string;
  paymentMethod?: string;
  itemsTotal: number;
  shippingTotal: number;
  grandTotal: number;
  orderedAt: string;
  shipments: {
    id: number;
    producerId: number;
    producerName?: string;
    temperatureZone: string;
    status: string;
    shippingFee: number;
  }[];
};
export type OrderShipment = {
  id: number;
  producer: { id: number; businessName: string };
  temperatureZone: string;
  status: string;
  shippingFee: number;
  trackingNo: string | null;
  items: {
    id: number;
    productId: number | null;
    productName: string;
    quantity: number;
    subtotal: number;
  }[];
};
export type OrderDetail = Omit<OrderSummary, 'shipments'> & {
  shippingAddress: {
    name: string;
    postalCode: string;
    prefecture: string;
    city: string;
    addressLine1: string;
    addressLine2: string | null;
    phone: string;
  };
  shipments: OrderShipment[];
};
export type PaymentStatus = 'pending' | 'paid' | 'failed';
export type OrderQuery = { page?: number; paymentStatus?: PaymentStatus };
// 「お届け先は shippingAddress か addressId のどちらか一方」は定義書では表せないので、ここで型にする
export type OrderInput = (
  | { shippingAddress: ShippingAddress; addressId?: never }
  | { addressId: number; shippingAddress?: never }
) &
  Pick<OrderCreateBody, 'paymentMethod' | 'expectedGrandTotal'>;
/** 注文を作った結果（定義書のまま） */
export type OrderReceipt = Schemas['OrderReceipt'];
