-- ============================================================================
-- MIGRATION 14: Bütçe Planlama - Tutturulamayan Aylık Hedef Farkını Kalan Aylara Dağıtma
-- ============================================================================

CREATE OR REPLACE FUNCTION public.api_redistribute_budget_shortfall(
    p_yil INTEGER,
    p_tenant_id TEXT DEFAULT 'default',
    p_reference_month INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tenant TEXT := COALESCE(NULLIF(BTRIM(p_tenant_id), ''), 'default');
    v_cur_year INTEGER := EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER;
    v_cur_month INTEGER := EXTRACT(MONTH FROM CURRENT_DATE)::INTEGER;
    v_last_active_month INTEGER := NULL;
    v_closed_upto INTEGER := 0;
    v_annual_target NUMERIC := 0;
    v_closed_target NUMERIC := 0;
    v_closed_actual NUMERIC := 0;
    v_shortfall NUMERIC := 0;
    v_remaining_count INTEGER := 0;
    v_remaining_total NUMERIC := 0;
    v_per_month NUMERIC := 0;
    v_last_month_val NUMERIC := 0;
    v_m INTEGER;
    v_new_val NUMERIC;
    v_week_count INTEGER;
    v_week_val NUMERIC;
    v_wk RECORD;
BEGIN
    SELECT COALESCE(MAX(COALESCE(hedef_tutari, hedef_tutar, 0)), 0)
    INTO v_annual_target
    FROM public.yillik_satis_hedefleri
    WHERE yil = p_yil
      AND is_deleted IS NOT TRUE
      AND (tenant_id = v_tenant OR tenant_id = 'default' OR tenant_id IS NULL);

    WITH monthly_sales AS (
        SELECT
            EXTRACT(MONTH FROM tarih)::INTEGER AS ay,
            GREATEST(0, SUM(
                CASE
                    WHEN LOWER(COALESCE(fatura_turu, '')) LIKE '%iade%' THEN -COALESCE(genel_toplam, 0)
                    ELSE COALESCE(genel_toplam, 0)
                END
            )) AS actual_amt
        FROM public.faturalar
        WHERE is_deleted IS NOT TRUE
          AND iptal_mi IS NOT TRUE
          AND EXTRACT(YEAR FROM tarih)::INTEGER = p_yil
          AND (tenant_id = v_tenant OR tenant_id = 'default' OR tenant_id IS NULL)
          AND (LOWER(COALESCE(fatura_turu, '')) LIKE '%sat%')
        GROUP BY EXTRACT(MONTH FROM tarih)::INTEGER
    )
    SELECT MAX(ay) INTO v_last_active_month FROM monthly_sales WHERE actual_amt > 0;

    IF p_reference_month IS NOT NULL AND p_reference_month >= 1 AND p_reference_month <= 11 THEN
        v_closed_upto := p_reference_month;
    ELSIF p_yil < v_cur_year THEN
        RETURN jsonb_build_object('success', false, 'message', 'Geçmiş yıl için dağıtılacak kalan ay bulunmuyor.');
    ELSIF p_yil > v_cur_year THEN
        RETURN jsonb_build_object('success', false, 'message', 'Gelecek yıl henüz başlamadığı için açık fark bulunmuyor.');
    ELSE
        IF v_cur_month = 12 AND v_last_active_month IS NOT NULL AND v_last_active_month < 12 THEN
            v_closed_upto := v_last_active_month;
        ELSE
            v_closed_upto := v_cur_month - 1;
        END IF;
    END IF;

    IF v_closed_upto < 1 OR v_closed_upto >= 12 THEN
        RETURN jsonb_build_object('success', false, 'message', 'Fark dağıtımı için tamamlanmış en az 1 ay ve kalan en az 1 ay gerekir.');
    END IF;

    WITH monthly_sales AS (
        SELECT
            EXTRACT(MONTH FROM tarih)::INTEGER AS ay,
            GREATEST(0, SUM(
                CASE
                    WHEN LOWER(COALESCE(fatura_turu, '')) LIKE '%iade%' THEN -COALESCE(genel_toplam, 0)
                    ELSE COALESCE(genel_toplam, 0)
                END
            )) AS actual_amt
        FROM public.faturalar
        WHERE is_deleted IS NOT TRUE
          AND iptal_mi IS NOT TRUE
          AND EXTRACT(YEAR FROM tarih)::INTEGER = p_yil
          AND (tenant_id = v_tenant OR tenant_id = 'default' OR tenant_id IS NULL)
          AND (LOWER(COALESCE(fatura_turu, '')) LIKE '%sat%')
        GROUP BY EXTRACT(MONTH FROM tarih)::INTEGER
    ),
    monthly_targets AS (
        SELECT ay, COALESCE(MAX(COALESCE(hedef_tutari, hedef_tutar, hedef_ciro, 0)), 0) AS target_amt
        FROM public.satis_hedefleri
        WHERE yil = p_yil
          AND is_deleted IS NOT TRUE
          AND (tenant_id = v_tenant OR tenant_id = 'default' OR tenant_id IS NULL)
        GROUP BY ay
    )
    SELECT
        COALESCE(SUM(COALESCE(t.target_amt, 0)), 0),
        COALESCE(SUM(COALESCE(s.actual_amt, 0)), 0)
    INTO v_closed_target, v_closed_actual
    FROM generate_series(1, v_closed_upto) AS gs(ay)
    LEFT JOIN monthly_targets t ON t.ay = gs.ay
    LEFT JOIN monthly_sales s ON s.ay = gs.ay;

    v_shortfall := GREATEST(0, v_closed_target - v_closed_actual);
    IF v_shortfall <= 0 THEN
        RETURN jsonb_build_object(
            'success', true,
            'shortfall', 0,
            'closed_upto', v_closed_upto,
            'remaining_months', 12 - v_closed_upto,
            'message', 'Kapanan aylarda tutturulamayan hedef farkı bulunmuyor.'
        );
    END IF;

    v_remaining_count := 12 - v_closed_upto;
    IF v_annual_target > 0 THEN
        v_remaining_total := GREATEST(0, v_annual_target - v_closed_actual);
    ELSE
        SELECT COALESCE(SUM(COALESCE(hedef_tutari, hedef_tutar, hedef_ciro, 0)), 0)
        INTO v_remaining_total
        FROM public.satis_hedefleri
        WHERE yil = p_yil
          AND ay > v_closed_upto
          AND is_deleted IS NOT TRUE
          AND (tenant_id = v_tenant OR tenant_id = 'default' OR tenant_id IS NULL);
        v_remaining_total := v_remaining_total + v_shortfall;
    END IF;

    v_per_month := ROUND(v_remaining_total / v_remaining_count, 2);
    v_last_month_val := GREATEST(0, v_remaining_total - (v_per_month * (v_remaining_count - 1)));

    FOR v_m IN (v_closed_upto + 1)..12 LOOP
        v_new_val := CASE WHEN v_m = 12 THEN v_last_month_val ELSE v_per_month END;

        INSERT INTO public.satis_hedefleri (
            uuid, tenant_id, yil, mali_yil, ay, hedef_tutar, hedef_tutari, hedef_ciro, is_deleted, updated_at
        )
        VALUES (
            'satis_hedef_' || v_tenant || '_' || p_yil || '_' || v_m,
            v_tenant, p_yil, p_yil, v_m, v_new_val, v_new_val, v_new_val, false, NOW()
        )
        ON CONFLICT (uuid) DO UPDATE SET
            hedef_tutar = EXCLUDED.hedef_tutar,
            hedef_tutari = EXCLUDED.hedef_tutari,
            hedef_ciro = EXCLUDED.hedef_ciro,
            is_deleted = false,
            updated_at = NOW();

        SELECT COUNT(*) INTO v_week_count
        FROM generate_series(1, 53) AS w(wk)
        WHERE EXTRACT(ISOYEAR FROM make_date(p_yil, 1, 4) + ((w.wk - 1) * 7))::INTEGER = p_yil
          AND EXTRACT(MONTH FROM (date_trunc('week', make_date(p_yil, 1, 4) + ((w.wk - 1) * 7)) + interval '3 days'))::INTEGER = v_m;

        IF v_week_count > 0 THEN
            v_week_val := ROUND(v_new_val / v_week_count, 2);
            FOR v_wk IN
                SELECT w.wk
                FROM generate_series(1, 53) AS w(wk)
                WHERE EXTRACT(ISOYEAR FROM make_date(p_yil, 1, 4) + ((w.wk - 1) * 7))::INTEGER = p_yil
                  AND EXTRACT(MONTH FROM (date_trunc('week', make_date(p_yil, 1, 4) + ((w.wk - 1) * 7)) + interval '3 days'))::INTEGER = v_m
            LOOP
                INSERT INTO public.haftalik_satis_hedefleri (
                    uuid, tenant_id, yil, mali_yil, hafta, hafta_no, hedef_tutar, hedef_tutari, is_deleted, updated_at
                )
                VALUES (
                    'haftalik_hedef_' || v_tenant || '_' || p_yil || '_' || v_wk.wk,
                    v_tenant, p_yil, p_yil, v_wk.wk, v_wk.wk, v_week_val, v_week_val, false, NOW()
                )
                ON CONFLICT (uuid) DO UPDATE SET
                    hedef_tutar = EXCLUDED.hedef_tutar,
                    hedef_tutari = EXCLUDED.hedef_tutari,
                    is_deleted = false,
                    updated_at = NOW();
            END LOOP;
        END IF;
    END LOOP;

    RETURN jsonb_build_object(
        'success', true,
        'yil', p_yil,
        'closed_upto', v_closed_upto,
        'shortfall', v_shortfall,
        'remaining_months', v_remaining_count,
        'per_month_target', v_per_month,
        'last_month_target', v_last_month_val,
        'message', format('%s ₺ eksik tutar kalan %s aya dağıtıldı.', ROUND(v_shortfall, 2), v_remaining_count)
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.api_redistribute_budget_shortfall(INTEGER, TEXT, INTEGER) TO anon, authenticated, service_role;
