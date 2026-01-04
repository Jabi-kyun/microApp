import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LoanPage extends StatefulWidget {
  @override
  _LoanPageState createState() => _LoanPageState();
}

class _LoanPageState extends State<LoanPage> {
  final TextEditingController amountController = TextEditingController();
  final user = FirebaseAuth.instance.currentUser;

  bool isAdmin = false;

  @override
  void initState() {
    super.initState();
    checkRole();
  }

  Future<void> checkRole() async {
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .get();

    setState(() {
      isAdmin = doc['role'] == 'admin';
    });
  }

  Future<void> requestLoan() async {
    final amount = double.tryParse(amountController.text);
    if (amount == null || amount <= 0) return;

    await FirebaseFirestore.instance.collection('loans').add({
      'userId': user!.uid,
      'amount': amount,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'isDeleted': false, // ✅ soft delete field
    });

    amountController.clear();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Loan requested successfully')),
    );
  }

  Future<void> approveLoan(
      DocumentSnapshot loanDoc, double amount, String userId) async {
    final loanRef =
        FirebaseFirestore.instance.collection('loans').doc(loanDoc.id);
    final userRef =
        FirebaseFirestore.instance.collection('users').doc(userId);

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final userSnap = await transaction.get(userRef);
      final currentBalance = userSnap['balance'];

      transaction.update(loanRef, {'status': 'approved'});
      transaction.update(userRef, {'balance': currentBalance + amount});

      transaction.set(
        FirebaseFirestore.instance.collection('transactions').doc(),
        {
          'userId': userId,
          'type': 'loan',
          'amount': amount,
          'createdAt': FieldValue.serverTimestamp(),
          'isDeleted': false, // ✅ soft delete field
        },
      );
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Loan approved')),
    );
  }

  Future<void> rejectLoan(DocumentSnapshot loanDoc) async {
    await FirebaseFirestore.instance
        .collection('loans')
        .doc(loanDoc.id)
        .update({'isDeleted': true}); // soft delete

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Loan marked as deleted')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Loans')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // 👤 CLIENT: Request Loan
            if (!isAdmin) ...[
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Loan Amount',
                  prefixText: '₱ ',
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: requestLoan,
                  child: const Text('Request Loan'),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // 📋 Loans List
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('loans')
                    .where('isDeleted', isEqualTo: false) // ✅ exclude deleted
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs;

                  // Sort locally by createdAt descending
                  docs.sort((a, b) {
                    final aTime = a['createdAt'] as Timestamp?;
                    final bTime = b['createdAt'] as Timestamp?;
                    if (aTime == null || bTime == null) return 0;
                    return bTime.compareTo(aTime);
                  });

                  return ListView(
                    children: docs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;

                      return Card(
                        child: ListTile(
                          title: Text('₱${data['amount']}'),
                          subtitle: Text('Status: ${data['status']}'),
                          trailing: isAdmin && data['status'] == 'pending'
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.check,
                                          color: Colors.green),
                                      onPressed: () => approveLoan(
                                        doc,
                                        data['amount'],
                                        data['userId'],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.close,
                                          color: Colors.red),
                                      onPressed: () => rejectLoan(doc),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
