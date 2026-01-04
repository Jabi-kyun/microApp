import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentsPage extends StatefulWidget {
  @override
  _PaymentsPageState createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  final TextEditingController amountController = TextEditingController();
  final user = FirebaseAuth.instance.currentUser;
  bool isLoading = false;

  Future<void> makePayment() async {
    if (amountController.text.isEmpty) {
      _showError('Please enter an amount');
      return;
    }

    final amount = double.tryParse(amountController.text);

    if (amount == null || amount <= 0) {
      _showError('Enter a valid payment amount');
      return;
    }

    setState(() => isLoading = true);

    final userRef =
        FirebaseFirestore.instance.collection('users').doc(user!.uid);

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(userRef);

        if (!snapshot.exists) throw Exception('User record not found');

        final currentBalance = snapshot['balance'];

        if (amount > currentBalance) throw Exception('Insufficient balance');

        // ✅ Update balance
        transaction.update(userRef, {'balance': currentBalance - amount});

        // ✅ Save payment
        transaction.set(
          FirebaseFirestore.instance.collection('payments').doc(),
          {
            'userId': user!.uid,
            'amount': amount,
            'createdAt': FieldValue.serverTimestamp(),
            'isDeleted': false, // ✅ soft delete field
          },
        );

        // ✅ Save history
        transaction.set(
          FirebaseFirestore.instance.collection('transactions').doc(),
          {
            'userId': user!.uid,
            'type': 'payment',
            'amount': amount,
            'createdAt': FieldValue.serverTimestamp(),
            'isDeleted': false, // ✅ soft delete field
          },
        );
      });

      amountController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment successful')),
      );
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    } finally {
      setState(() => isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payments')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Payment Amount',
                prefixText: '₱ ',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: isLoading ? null : makePayment,
                child: isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Pay Now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
