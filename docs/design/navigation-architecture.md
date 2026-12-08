# Navigation architecture

| App | Existing structure | Redesign direction and current implementation |
| --- | --- | --- |
| Customer | Home, Categories, Cart, Orders and Account. Delivery appeared inside the catalogue results after search. | The five primary destinations retain their route stack and guards. Home shows delivery first and adds a direct cart shortcut. Home presents top-level category filters and Categories retains the hierarchy. Search and filtered results use the same scoped server catalogue. |
| Staff | Authentication leads to server-authorized role and store selection, then role-specific content. Assignment details and switching used separate controls. | A single assignment panel groups store, operator and workspace switching. Receiver exposes scanning before manual entry and work queues. Picker, Rider, Call Desk and Manager continue using their existing role-scoped panels. |
| Admin | Overview, reports and all store operations were grouped together. Global administration was grouped separately. | The sidebar now groups Overview, Commerce, Catalogue and inventory, Fulfilment and delivery, Finance, Reports and audit, and Administration. Group disclosure controls preserve keyboard access, and the compact rail retains icon shortcuts. Existing URLs, store scoping and global permission checks apply. |
