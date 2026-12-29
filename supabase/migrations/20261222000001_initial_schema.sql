
-- ثَمَن | THAMAN — Multi-Tenant PostgreSQL Schema & Row Level Security (Supabase)
-- Migration: 20261222000001_initial_schema.sql

create extension if not exists "pgcrypto";

-- =============================================================================
-- 1. ENUMS
-- =============================================================================
create type public.user_role as enum ('admin', 'employee');
create type public.profit_method as enum ('fixed', 'cost_percent', 'sale_percent');
create type public.purchase_method as enum ('pack', 'piece');

-- =============================================================================
-- 2. TABLES
-- =============================================================================

-- المحلات التجارية (Tenants)
create table public.shops (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 1 and 80),
  currency text not null default 'ر.ي' check (currency = 'ر.ي'),
  wholesale_enabled boolean not null default true,
  confirm_exit boolean not null default true,
  profit_method public.profit_method not null default 'cost_percent',
  profit_value numeric(12, 3) not null default 15 check (profit_value >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint valid_sale_percent check (
    profit_method <> 'sale_percent' or profit_value < 100
  )
);

-- ملفات المستخدمين المرتبطة بـ auth.users
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  shop_id uuid not null references public.shops (id) on delete cascade,
  full_name text not null check (char_length(trim(full_name)) between 1 and 80),
  role public.user_role not null default 'employee',
  is_active boolean not null default true,
  created_at timestamptz not null default now()