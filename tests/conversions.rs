use convi::{ExpectFrom, ExpectInto};

#[test]
fn expect_conversions_preserve_in_range_values() {
    assert_eq!(u8::expect_from(255_u32), 255);
    let signed: i8 = (-128_i32).expect_into();
    assert_eq!(signed, -128);
}

#[test]
#[should_panic(expected = "data conversion invariant")]
fn expect_into_rejects_overflow() {
    let _: u8 = 256_u32.expect_into();
}
