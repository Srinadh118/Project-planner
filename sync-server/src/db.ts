import pg from "pg";
import dotenv from "dotenv";

dotenv.config();

export type QueryResult<T> = { rows: T[] };
export interface Queryable {
  query<T = Record<string, unknown>>(text: string, values?: unknown[]): Promise<QueryResult<T>>;
}
export interface TransactionClient extends Queryable {
  query<T = Record<string, unknown>>(text: string, values?: unknown[]): Promise<QueryResult<T>>;
  release(): void;
}
export interface Database extends Queryable {
  connect(): Promise<TransactionClient>;
}

export const pool = new pg.Pool({ connectionString: process.env.DATABASE_URL });

export async function closePool(): Promise<void> {
  await pool.end();
}
