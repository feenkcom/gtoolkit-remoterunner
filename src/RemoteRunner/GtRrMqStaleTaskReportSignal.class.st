Class {
	#name : #GtRrMqStaleTaskReportSignal,
	#superclass : #GtRemoteRunnerSignal,
	#instVars : [
		'taskId',
		'taskContextId',
		'jobId'
	],
	#category : #RemoteRunner
}

{ #category : #initialization }
GtRrMqStaleTaskReportSignal >> initializeFromTimestamp: aDateAndTime andData: aCollection [
	super initializeFromTimestamp: aDateAndTime andData: aCollection.
	taskId := aCollection at: 3.
	taskContextId := aCollection at: 4.
	jobId := aCollection at: 5
]

{ #category : #accessing }
GtRrMqStaleTaskReportSignal >> jobId [
	^jobId
]

{ #category : #accessing }
GtRrMqStaleTaskReportSignal >> jobId: anObject [
	jobId := anObject
]

{ #category : #printing }
GtRrMqStaleTaskReportSignal >> printOneLineContentsOn: aStream [
	super printOneLineContentsOn: aStream.
	aStream
		<< ' | ';
		<< taskId asString;
		<< ' | ';
		<< taskContextId asString;
		<< ' | ';
		<< jobId asString
]

{ #category : #accessing }
GtRrMqStaleTaskReportSignal >> signalTypeLabel [
	^'MQ Stale Task Report Signal'
]

{ #category : #accessing }
GtRrMqStaleTaskReportSignal >> taskContextId [
	^taskContextId
]

{ #category : #accessing }
GtRrMqStaleTaskReportSignal >> taskContextId: anObject [
	taskContextId := anObject
]

{ #category : #accessing }
GtRrMqStaleTaskReportSignal >> taskId [
	^taskId
]

{ #category : #accessing }
GtRrMqStaleTaskReportSignal >> taskId: anObject [
	taskId := anObject
]
