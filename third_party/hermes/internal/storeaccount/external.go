package storeaccount

// SessionFromValues builds a Session from externally supplied StoreServices
// credentials (e.g. the device's existing signed-in login), bypassing the
// interactive authentication flow. The caller owns passwordToken.
func SessionFromValues(dsid uint64, passwordToken []byte, storefront, pod string) (*Session, error) {
	session := &Session{
		dsid:          dsid,
		passwordToken: append([]byte(nil), passwordToken...),
		storefront:    storefront,
		pod:           pod,
	}
	if err := session.validate(); err != nil {
		session.Clear()
		return nil, err
	}
	return session, nil
}
